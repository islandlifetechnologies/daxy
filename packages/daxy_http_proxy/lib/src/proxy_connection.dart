import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';

import 'certificate_authority.dart';
import 'interceptor.dart';

final _log = Logger('dart_proxy.connection');

/// Hop-by-hop headers that must not be forwarded.
const _hopByHopHeaders = {
  'connection',
  'keep-alive',
  'proxy-authenticate',
  'proxy-authorization',
  'te',
  'trailers',
  'transfer-encoding',
  'upgrade',
  'proxy-connection',
};

/// The `Accept-Encoding` sent upstream. Limited to encodings the proxy can
/// decode with `dart:io` so interceptors always see a decoded body.
const _upstreamAcceptEncoding = 'gzip, deflate';

/// Handles a single raw [Socket] accepted by the proxy server.
///
/// Supports:
/// - **HTTP CONNECT** tunnelling with TLS interception (MITM).  The proxy
///   terminates the client TLS session (using a dynamically-generated leaf
///   certificate signed by the local CA) and establishes a new TLS session
///   with the upstream server.
/// - **Plain HTTP** proxying.
class const ProxyConnection({
  required final CertificateAuthority _ca,
  required final Socket _clientSocket,
  required final List<ProxyInterceptor> _interceptors,
}) {
  static Future<List<int>> _collectBytes(dynamic src) async {
    final bytes = <int>[];
    await for (final chunk in src as Stream<List<int>>) {
      bytes.addAll(chunk);
    }
    return bytes;
  }

  static int? _contentLength(HttpHeaders headers) {
    int? value;
    headers.forEach((name, values) {
      if (name.toLowerCase() == 'content-length' && values.isNotEmpty) {
        value = int.tryParse(values.first);
      }
    });
    return value;
  }

  /// Reads the full upstream response and decodes its body according to
  /// `Content-Encoding` (gzip / x-gzip / deflate), so interceptors and the
  /// client receive the plain contents.
  ///
  /// If the encoding is unknown or decoding fails, the body and headers are
  /// passed through untouched.
  static Future<ProxyResponse> _decodedResponse(
    HttpClientResponse upResp, {
    bool silent = false,
  }) async {
    final raw = await _collectBytes(upResp);
    final headers = ProxyHttpHeaders.copyOf(upResp.headers);

    final encodingHeader = upResp.headers.value(
      HttpHeaders.contentEncodingHeader,
    );
    if (encodingHeader == null || raw.isEmpty) {
      return _MutableProxyResponse(
        body: raw,
        headers: headers,
        statusCode: upResp.statusCode,
      );
    }

    // Encodings are listed in the order applied; undo them in reverse.
    final encodings = encodingHeader
        .split(',')
        .map((e) => e.trim().toLowerCase())
        .where((e) => e.isNotEmpty && e != 'identity')
        .toList()
        .reversed;

    var body = raw;
    try {
      for (final encoding in encodings) {
        body = switch (encoding) {
          'gzip' || 'x-gzip' => gzip.decode(body),
          'deflate' => _inflate(body),
          _ => throw UnsupportedError('Unsupported encoding: $encoding'),
        };
      }
    } catch (e) {
      if (!silent) {
        _log.fine('Not decoding body (Content-Encoding: $encodingHeader): $e');
      }
      return _MutableProxyResponse(
        body: raw,
        headers: headers,
        statusCode: upResp.statusCode,
      );
    }

    headers
      ..removeAll(HttpHeaders.contentEncodingHeader)
      ..contentLength = body.length;
    if (!silent) {
      _log.fine(
        'Decoded $encodingHeader body: ${raw.length} → ${body.length} bytes',
      );
    }
    return _MutableProxyResponse(
      body: body,
      headers: headers,
      statusCode: upResp.statusCode,
    );
  }

  /// `deflate` is specified as zlib-wrapped, but some servers send raw
  /// DEFLATE; try zlib first, then raw.
  static List<int> _inflate(List<int> data) {
    try {
      return zlib.decode(data);
    } on FormatException {
      return ZLibDecoder(raw: true).convert(data);
    }
  }

  static _MutableProxyRequest _makeMutableProxyRequest({
    List<int>? body,
    required Map<String, String> headers,
    required String method,
    required Uri url,
  }) {
    return _MutableProxyRequest(
      body: body,
      method: method,
      rawHeaders: headers,
      url: url,
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static _RawRequest? _parseRawRequest(List<int> bytes) {
    final raw = String.fromCharCodes(bytes);
    final headerEnd = raw.indexOf('\r\n\r\n');
    if (headerEnd < 0) return null;

    final lines = raw.substring(0, headerEnd).split('\r\n');
    if (lines.isEmpty) return null;

    final requestLineParts = lines[0].split(' ');
    if (requestLineParts.length < 2) return null;

    final headers = <String, String>{};
    int? contentLength;
    for (final line in lines.skip(1)) {
      final ci = line.indexOf(':');
      if (ci > 0) {
        final name = line.substring(0, ci).trim().toLowerCase();
        final value = line.substring(ci + 1).trim();
        headers[name] = value;
        if (name == 'content-length') contentLength = int.tryParse(value);
      }
    }

    final bodyStart = headerEnd + 4;
    final body =
        contentLength != null && bodyStart + contentLength <= bytes.length
        ? bytes.sublist(bodyStart, bodyStart + contentLength)
        : <int>[];

    return _RawRequest(
      body: body.isNotEmpty ? body : null,
      method: requestLineParts[0],
      path: requestLineParts[1],
      rawHeaders: headers,
    );
  }

  static Future<_RequestReadResult> _readRequestBytes(Socket socket) async {
    final buffer = <int>[];
    final completer = Completer<_RequestReadResult>();
    StreamSubscription<List<int>>? subscription;

    Future<void> finishWithResult(_RequestReadResult result) async {
      if (completer.isCompleted) {
        return;
      }
      // IMPORTANT: pause rather than cancel. Cancelling the only listener of a
      // dart:io `Socket` stream calls `shutdown(SocketDirection.receive)` on
      // the underlying raw socket, which makes any subsequent
      // `SecureSocket.secureServer()` fail (on macOS `getpeername` returns
      // EINVAL) and resets the client connection. Pausing disables read events
      // while keeping the socket intact so it can be detached for TLS.
      subscription?.pause();
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    }

    Future<void> finishWithError(Object error, StackTrace stack) async {
      if (completer.isCompleted) {
        return;
      }
      if (subscription != null) {
        await subscription.cancel();
      }
      if (!completer.isCompleted) {
        completer.completeError(error, stack);
      }
    }

    Future<void> maybeResolveRequest() async {
      if (completer.isCompleted) {
        return;
      }

      final text = String.fromCharCodes(buffer);
      final headerEnd = text.indexOf('\r\n\r\n');
      if (headerEnd < 0) {
        if (buffer.length > 65536) {
          await finishWithError(
            StateError('Headers too large'),
            StackTrace.current,
          );
        }
        return;
      }

      final headersText = text.substring(0, headerEnd);
      final lines = headersText.split('\r\n');
      if (lines.isEmpty) {
        return;
      }

      final requestLineParts = lines[0].split(' ');
      if (requestLineParts.length < 2) {
        await finishWithError(
          StateError('Malformed request line: ${lines[0]}'),
          StackTrace.current,
        );
        return;
      }

      final headerNameValue = <String, String>{};
      for (final line in lines.skip(1)) {
        final idx = line.indexOf(':');
        if (idx > 0) {
          final name = line.substring(0, idx).trim().toLowerCase();
          final value = line.substring(idx + 1).trim();
          headerNameValue[name] = value;
        }
      }

      final contentLength = headerNameValue['content-length'];
      final expectedLength = contentLength == null
          ? null
          : int.tryParse(contentLength);
      final headersLength = headerEnd + 4;
      final totalLength = expectedLength == null
          ? headersLength
          : headersLength + expectedLength;

      if (buffer.length < totalLength) {
        return;
      }

      final requestBytes = buffer.sublist(0, totalLength);
      final trailingBytes = buffer.length > totalLength
          ? buffer.sublist(totalLength)
          : const <int>[];

      await finishWithResult(
        _RequestReadResult(
          requestBytes: requestBytes,
          trailingBytes: trailingBytes,
        ),
      );
    }

    subscription = socket.listen(
      (chunk) async {
        if (completer.isCompleted) {
          return;
        }

        buffer.addAll(chunk);
        await maybeResolveRequest();
      },
      onDone: () async {
        if (!completer.isCompleted) {
          await finishWithResult(
            _RequestReadResult(
              requestBytes: buffer,
              trailingBytes: const <int>[],
            ),
          );
        }
      },
      onError: (Object error, StackTrace stack) async {
        await finishWithError(error, stack);
      },
    );

    return completer.future;
  }

  static String _statusText(int code) => switch (code) {
    200 => 'OK',
    201 => 'Created',
    204 => 'No Content',
    301 => 'Moved Permanently',
    302 => 'Found',
    304 => 'Not Modified',
    400 => 'Bad Request',
    401 => 'Unauthorized',
    403 => 'Forbidden',
    404 => 'Not Found',
    500 => 'Internal Server Error',
    502 => 'Bad Gateway',
    503 => 'Service Unavailable',
    _ => 'Unknown',
  };

  static Future<void> _writeHttpResponse({
    required String method,
    required ProxyResponse proxyResp,
    required HttpRequest req,
  }) async {
    final isHead = method.toUpperCase() == 'HEAD';
    req.response.statusCode = proxyResp.statusCode;
    proxyResp.headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (_hopByHopHeaders.contains(lower)) return;
      // Content-Length is recomputed from the (possibly decoded or
      // rewritten) body below, except for HEAD where there is no body.
      if (lower == 'content-length' && !isHead) return;
      for (final v in values) {
        try {
          req.response.headers.add(name, v);
        } catch (_) {}
      }
    });
    if (!isHead) {
      req.response.headers.contentLength = proxyResp.body.length;
      req.response.add(proxyResp.body);
    }
    await req.response.close();
  }

  static void _writeRawHttpResponse({
    required List<int> body,
    required HttpHeaders headers,
    required Socket socket,
    required int statusCode,
  }) {
    final hasBodyLengthMismatch =
        _contentLength(headers) != null &&
        _contentLength(headers) != body.length;

    socket.write('HTTP/1.1 $statusCode ${_statusText(statusCode)}\r\n');
    headers.forEach((name, values) {
      final lower = name.toLowerCase();
      if (_hopByHopHeaders.contains(lower)) return;
      if (lower == 'content-length' || lower == 'transfer-encoding') return;
      if (hasBodyLengthMismatch && lower == 'content-encoding') return;
      socket.write('$name: ${values.join(', ')}\r\n');
    });
    socket.write('Content-Length: ${body.length}\r\nConnection: close\r\n\r\n');
    socket.add(body);
  }

  /// Handles the connection lifecycle.
  Future<void> handle() async {
    unawaited(
      _clientSocket.done.catchError((Object e, StackTrace s) {
        _log.fine('Client socket error', e, s);
      }),
    );
    try {
      await _handleConnection();
    } catch (e) {
      // no-op because there's nothing that can be done anyway
    } finally {
      try {
        _clientSocket.destroy();
      } catch (_) {}
    }
  }

  Future<ProxyRequest> _applyRequestInterceptors(ProxyRequest req) async {
    var current = req;
    for (final interceptor in _interceptors) {
      current = await interceptor.onRequest(current);
    }
    return current;
  }

  Future<ProxyResponse> _applyResponseInterceptors(
    ProxyRequest req,
    ProxyResponse resp,
  ) async {
    var current = resp;
    for (final interceptor in _interceptors) {
      current = await interceptor.onResponse(req, current);
    }
    return current;
  }

  // ---------------------------------------------------------------------------
  // HTTPS CONNECT interception
  // ---------------------------------------------------------------------------

  Future<void> _handleConnect(
    String hostPort,
    List<int> bufferedClientHello,
  ) async {
    final colonIdx = hostPort.lastIndexOf(':');
    final host = colonIdx >= 0 ? hostPort.substring(0, colonIdx) : hostPort;
    final port = colonIdx >= 0
        ? int.tryParse(hostPort.substring(colonIdx + 1)) ?? 443
        : 443;

    _log.fine('CONNECT $host:$port');

    // ACK so the client begins TLS.
    _clientSocket.write('HTTP/1.1 200 Connection Established\r\n\r\n');
    await _clientSocket.flush();

    // Preserve any bytes already buffered after the CONNECT request terminator,
    // then hand the socket directly to `secureServer()`. Reading from the socket
    // with a temporary listener here can consume the ClientHello before the TLS
    // layer starts, so we intentionally do not attach another read subscription.
    final ctx = _ca.securityContextForHost(host);
    SecureSocket tlsClient;
    try {
      tlsClient = await SecureSocket.secureServer(
        _clientSocket,
        ctx,
        bufferedData: bufferedClientHello,
      );
    } catch (e) {
      return;
    }

    _log.fine('MITM tunnel open: client↔proxy↔$host:$port');

    // Spin up an HTTP server on the decrypted client stream.
    ({HttpServer httpServer, ServerSocket loopback})? tunnel;
    HttpClient? httpClient;
    try {
      tunnel = await _streamToHttpServer(tlsClient);
      httpClient = HttpClient()
        ..connectionTimeout = const Duration(seconds: 30)
        ..autoUncompress = false
        ..badCertificateCallback = (_, _, _) => true;

      await for (final req in tunnel.httpServer) {
        await _handleInterceptedRequest(
          host: host,
          httpClient: httpClient,
          port: port,
          req: req,
          scheme: 'https',
        );
      }
    } finally {
      if (tunnel != null) {
        await tunnel.httpServer.close(force: true).catchError((_) {});
        await tunnel.loopback.close().catchError((_) => tunnel!.loopback);
      }
      httpClient?.close(force: true);
      tlsClient.destroy();
    }
  }

  Future<void> _handleConnection() async {
    _RequestReadResult requestRead;
    try {
      requestRead = await _readRequestBytes(_clientSocket);
    } catch (e) {
      // no-op, can't do anything anyway
      return;
    }

    if (requestRead.requestBytes.isEmpty) {
      return;
    }

    final raw = String.fromCharCodes(requestRead.requestBytes);
    final headerEnd = raw.indexOf('\r\n\r\n');
    if (headerEnd < 0) {
      return;
    }

    final firstLine = raw.substring(0, raw.indexOf('\r\n'));
    final parts = firstLine.split(' ');
    if (parts.length < 2) {
      _log.warning('Malformed request line: $firstLine');
      return;
    }

    final method = parts[0].toUpperCase();

    if (method == 'CONNECT') {
      await _handleConnect(parts[1], requestRead.trailingBytes);
    } else {
      await _handlePlainHttp(requestRead.requestBytes);
    }
  }

  // ---------------------------------------------------------------------------
  // Per-request forwarding
  // ---------------------------------------------------------------------------

  Future<void> _handleInterceptedRequest({
    required String host,
    required HttpClient httpClient,
    required int port,
    required HttpRequest req,
    required String scheme,
  }) async {
    final bodyBytes = await _collectBytes(req);

    final targetUrl = Uri(
      host: host,
      path: req.uri.path.isEmpty ? '/' : req.uri.path,
      port: port,
      query: req.uri.hasQuery ? req.uri.query : null,
      scheme: scheme,
    );

    final proxyReq = _DartHttpProxyRequest(
      body: bodyBytes.isNotEmpty ? bodyBytes : null,
      headers: req.headers,
      method: req.method,
      url: targetUrl,
    );

    final intercepted = await _applyRequestInterceptors(proxyReq);
    if (!intercepted.silent) {
      _log.info('→ ${intercepted.method} ${intercepted.url}');
    }

    if (intercepted.response != null) {
      final proxyResp = intercepted.response!;
      if (!intercepted.silent) {
        _log.info('← ${proxyResp.statusCode} ${intercepted.url}');
      }
      await _writeHttpResponse(
        method: intercepted.method,
        proxyResp: proxyResp,
        req: req,
      );
      return;
    }

    HttpClientRequest? upReq;
    try {
      upReq = await httpClient.openUrl(intercepted.method, intercepted.url);

      intercepted.headers.forEach((name, values) {
        if (!_hopByHopHeaders.contains(name.toLowerCase())) {
          for (final v in values) {
            try {
              upReq!.headers.add(name, v);
            } catch (_) {}
          }
        }
      });
      upReq.headers.set(
        'Host',
        intercepted.url.host.isNotEmpty ? intercepted.url.host : host,
      );
      upReq.headers.set(
        HttpHeaders.acceptEncodingHeader,
        _upstreamAcceptEncoding,
      );

      if (intercepted.body != null && intercepted.body!.isNotEmpty) {
        upReq.headers.contentLength = intercepted.body!.length;
        upReq.add(intercepted.body!);
      }

      final upResp = await upReq.close();
      upReq = null;
      final proxyResp = await _applyResponseInterceptors(
        intercepted,
        await _decodedResponse(upResp, silent: intercepted.silent),
      );

      if (!intercepted.silent) {
        _log.info('← ${proxyResp.statusCode} ${intercepted.url}');
      }

      await _writeHttpResponse(
        method: intercepted.method,
        proxyResp: proxyResp,
        req: req,
      );
    } catch (e) {
      upReq?.abort();
      if (!intercepted.silent) {
        _log.warning('Upstream error for ${intercepted.url}', e);
      }
      try {
        req.response.statusCode = HttpStatus.badGateway;
        await req.response.close();
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------------------
  // Plain HTTP proxying
  // ---------------------------------------------------------------------------

  Future<void> _handlePlainHttp(List<int> buffered) async {
    // Re-parse the buffered request.
    final parsed = _parseRawRequest(buffered);
    if (parsed == null) return;

    Uri url;
    try {
      url = Uri.parse(parsed.path);
    } catch (_) {
      return;
    }

    final proxyReq = _makeMutableProxyRequest(
      body: parsed.body,
      headers: parsed.rawHeaders,
      method: parsed.method,
      url: url,
    );

    final intercepted = await _applyRequestInterceptors(proxyReq);

    if (intercepted.response != null) {
      final proxyResp = intercepted.response!;
      _writeRawHttpResponse(
        body: proxyResp.body,
        headers: proxyResp.headers,
        socket: _clientSocket,
        statusCode: proxyResp.statusCode,
      );
      await _clientSocket.flush();
      return;
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30)
      ..autoUncompress = false;

    var responseWritten = false;
    HttpClientRequest? upReq;
    try {
      upReq = await client.openUrl(intercepted.method, intercepted.url);
      intercepted.headers.forEach((name, values) {
        if (!_hopByHopHeaders.contains(name.toLowerCase())) {
          for (final v in values) {
            try {
              upReq!.headers.add(name, v);
            } catch (_) {}
          }
        }
      });
      upReq.headers.set(
        HttpHeaders.acceptEncodingHeader,
        _upstreamAcceptEncoding,
      );

      if (intercepted.body != null) {
        upReq.headers.contentLength = intercepted.body!.length;
        upReq.add(intercepted.body!);
      }

      final upResp = await upReq.close();
      upReq = null;
      final proxyResp = await _applyResponseInterceptors(
        intercepted,
        await _decodedResponse(upResp, silent: intercepted.silent),
      );

      responseWritten = true;
      _writeRawHttpResponse(
        body: proxyResp.body,
        headers: proxyResp.headers,
        socket: _clientSocket,
        statusCode: proxyResp.statusCode,
      );
      await _clientSocket.flush();
    } catch (e) {
      upReq?.abort();
      if (!intercepted.silent) {
        _log.warning(
          'Error proxying HTTP -- ${intercepted.method} ${intercepted.url}',
        );
      }
      if (!responseWritten) {
        try {
          _clientSocket.write(
            'HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n',
          );
          await _clientSocket.flush();
        } catch (_) {}
      }
    } finally {
      client.close(force: true);
    }
  }

  /// Wraps a [Stream<List<int>>] into an [HttpServer] using a pipe via a
  /// loopback server socket so we can use Dart's built-in HTTP parser.
  ///
  /// Traffic is piped in **both** directions: decrypted client bytes are fed
  /// into the loopback socket (requests), and everything the [HttpServer]
  /// writes back (responses) is forwarded to [tlsClient] to be re-encrypted.
  /// When either side finishes, the server is closed so the caller's
  /// `await for` loop over it terminates.
  Future<({HttpServer httpServer, ServerSocket loopback})> _streamToHttpServer(
    SecureSocket tlsClient,
  ) async {
    // Open a loopback server socket to act as the "server" side.
    final loopback = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final httpServer = HttpServer.listenOn(loopback);

    // Open a client connection to the loopback server.
    final Socket loopSocket;
    try {
      loopSocket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        loopback.port,
      );
    } catch (_) {
      await httpServer.close(force: true).catchError((_) {});
      await loopback.close().catchError((_) => loopback);
      tlsClient.destroy();
      rethrow;
    }

    var closed = false;
    void shutdown() {
      if (closed) return;
      closed = true;
      unawaited(httpServer.close(force: true).catchError((_) {}));
      unawaited(loopback.close().catchError((_) => loopback));
      loopSocket.destroy();
      tlsClient.destroy();
    }

    // Handle asynchronous write errors on both sockets' `done` futures (e.g.
    // ECONNRESET when the client disconnects mid-response), which otherwise
    // surface as unhandled errors without a stack trace and crash the process.
    unawaited(
      tlsClient.done.then((_) => shutdown(), onError: (_) => shutdown()),
    );
    unawaited(
      loopSocket.done.then((_) => shutdown(), onError: (_) => shutdown()),
    );

    // Client → HttpServer: decrypted request bytes.
    tlsClient.listen(
      (data) {
        if (closed) return;
        try {
          loopSocket.add(data);
        } catch (_) {
          shutdown();
        }
      },
      cancelOnError: true,
      onDone: () {
        // Half-close so in-flight responses can still be delivered; the
        // HttpServer closes its side once idle, which triggers shutdown().
        unawaited(loopSocket.close().catchError((_) => shutdown()));
      },
      onError: (Object _) => shutdown(),
    );

    // HttpServer → client: response bytes, re-encrypted by the TLS socket.
    loopSocket.listen(
      (data) {
        if (closed) return;
        try {
          tlsClient.add(data);
        } catch (_) {
          shutdown();
        }
      },
      cancelOnError: true,
      onDone: () async {
        try {
          await tlsClient.flush();
        } catch (_) {}
        shutdown();
      },
      onError: (Object _) => shutdown(),
    );

    return (httpServer: httpServer, loopback: loopback);
  }
}

// ---------------------------------------------------------------------------
// Internal types
// ---------------------------------------------------------------------------

class const _RequestReadResult({
  required final List<int> requestBytes,
  required final List<int> trailingBytes,
});

class const _RawRequest({
  final List<int>? body,
  required final String method,
  required final String path,
  required final Map<String, String> rawHeaders,
});

/// A [ProxyRequest] backed by a [dart:io] [HttpRequest] (used for CONNECT).
class const _DartHttpProxyRequest({
  @override final List<int>? body,
  @override required final HttpHeaders headers,
  @override required final String method,
  @override required final Uri url,
}) implements ProxyRequest {
  @override
  ProxyResponse? get response => null;

  @override
  bool get silent => false;
}

/// A mutable [ProxyRequest] backed by raw header maps (used for plain HTTP).
class const _MutableProxyRequest({
  @override final List<int>? body,
  @override required final String method,
  required final Map<String, String> rawHeaders,
  @override required final Uri url,
}) implements ProxyRequest {
  @override
  HttpHeaders get headers => _MapHttpHeaders(rawHeaders);

  @override
  ProxyResponse? get response => null;

  @override
  bool get silent => false;
}

/// A mutable [ProxyResponse] backed by a [dart:io] [HttpHeaders].
class _MutableProxyResponse({
  @override required final List<int> body,
  @override required final HttpHeaders headers,
  @override required final int statusCode,
}) implements ProxyResponse;

/// A minimal read-only [HttpHeaders] wrapper around a [Map<String,String>].
class const _MapHttpHeaders(final Map<String, String> _map)
    implements HttpHeaders {
  // Required fields with sensible defaults.
  @override
  bool get chunkedTransferEncoding => false;

  @override
  List<String>? operator [](String name) {
    final v = _map[name.toLowerCase()];
    return v == null ? null : [v];
  }

  @override
  int get contentLength => -1;

  @override
  ContentType? get contentType => null;

  @override
  DateTime? get date => null;

  @override
  DateTime? get expires => null;

  @override
  String? get host => _map['host'];

  @override
  DateTime? get ifModifiedSince => null;

  @override
  bool get persistentConnection => false;

  @override
  int? get port => null;
  @override
  set chunkedTransferEncoding(bool value) {}

  @override
  set contentLength(int value) {}
  @override
  set contentType(ContentType? value) {}

  @override
  set date(DateTime? value) {}
  @override
  set expires(DateTime? value) {}

  @override
  set host(String? value) {
    if (value == null) {
      _map.remove('host');
    } else {
      _map['host'] = value;
    }
  }

  @override
  set ifModifiedSince(DateTime? value) {}

  @override
  set persistentConnection(bool value) {}
  @override
  set port(int? value) {}

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name.toLowerCase()] = value.toString();
  }

  @override
  void clear() => _map.clear();

  @override
  void forEach(void Function(String name, List<String> values) action) {
    for (final entry in _map.entries) {
      action(entry.key, [entry.value]);
    }
  }

  @override
  void noFolding(String name) {}

  @override
  void remove(String name, Object value) {
    _map.remove(name.toLowerCase());
  }

  @override
  void removeAll(String name) {
    _map.remove(name.toLowerCase());
  }

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name.toLowerCase()] = value.toString();
  }

  @override
  String? value(String name) => _map[name.toLowerCase()];
}

/// A mutable multi-value [HttpHeaders] implementation.
///
/// Used to hand interceptors a writable copy of upstream response headers
/// (dart:io's [HttpClientResponse.headers] is immutable), e.g. so the proxy
/// can drop `Content-Encoding` after decoding the body, or so interceptors can
/// construct custom [ProxyRequest] and [ProxyResponse] headers. Unlike
/// [_MapHttpHeaders], repeated headers such as `Set-Cookie` are preserved.
class ProxyHttpHeaders() implements HttpHeaders {
  factory ProxyHttpHeaders.copyOf(HttpHeaders source) {
    final copy = ProxyHttpHeaders();
    source.forEach((name, values) {
      copy._map[name.toLowerCase()] = List<String>.of(values);
    });
    return copy;
  }

  factory ProxyHttpHeaders.fromMap(Map<dynamic, dynamic> map) {
    final headers = ProxyHttpHeaders();
    for (final entry in map.entries) {
      if (entry.value != null) {
        headers.set(entry.key.toString(), entry.value!);
      }
    }
    return headers;
  }

  final Map<String, List<String>> _map = {};

  @override
  bool get chunkedTransferEncoding =>
      _map['transfer-encoding']?.any((v) => v.toLowerCase() == 'chunked') ??
      false;

  @override
  List<String>? operator [](String name) => _map[name.toLowerCase()];

  @override
  int get contentLength =>
      int.tryParse(_map['content-length']?.firstOrNull ?? '') ?? -1;

  @override
  ContentType? get contentType {
    final v = _map['content-type']?.firstOrNull;
    return v == null ? null : ContentType.parse(v);
  }

  @override
  DateTime? get date => _parseDate('date');

  @override
  DateTime? get expires => _parseDate('expires');

  @override
  String? get host => _map['host']?.firstOrNull?.split(':').first;

  @override
  DateTime? get ifModifiedSince => _parseDate('if-modified-since');

  @override
  bool get persistentConnection =>
      !(_map['connection']?.any((v) => v.toLowerCase() == 'close') ?? false);

  @override
  int? get port {
    final h = _map['host']?.firstOrNull;
    final idx = h?.lastIndexOf(':') ?? -1;
    return idx < 0 ? null : int.tryParse(h!.substring(idx + 1));
  }

  @override
  set chunkedTransferEncoding(bool value) {
    if (value) {
      set(HttpHeaders.transferEncodingHeader, 'chunked');
    } else {
      removeAll(HttpHeaders.transferEncodingHeader);
    }
  }

  @override
  set contentLength(int value) {
    if (value < 0) {
      removeAll(HttpHeaders.contentLengthHeader);
    } else {
      set(HttpHeaders.contentLengthHeader, value.toString());
    }
  }

  @override
  set contentType(ContentType? value) {
    if (value == null) {
      removeAll(HttpHeaders.contentTypeHeader);
    } else {
      set(HttpHeaders.contentTypeHeader, value.toString());
    }
  }

  @override
  set date(DateTime? value) => _setDate('date', value);

  @override
  set expires(DateTime? value) => _setDate('expires', value);

  @override
  set host(String? value) {
    if (value == null) {
      removeAll(HttpHeaders.hostHeader);
    } else {
      set(HttpHeaders.hostHeader, value);
    }
  }

  @override
  set ifModifiedSince(DateTime? value) => _setDate('if-modified-since', value);

  @override
  set persistentConnection(bool value) {}
  @override
  set port(int? value) {}

  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    final values = _map.putIfAbsent(name.toLowerCase(), () => []);
    if (value is Iterable) {
      values.addAll(value.map((v) => v.toString()));
    } else {
      values.add(value.toString());
    }
  }

  @override
  void clear() => _map.clear();

  @override
  void forEach(void Function(String name, List<String> values) action) {
    for (final entry in _map.entries) {
      action(entry.key, List.unmodifiable(entry.value));
    }
  }

  @override
  void noFolding(String name) {}

  @override
  void remove(String name, Object value) {
    final key = name.toLowerCase();
    final values = _map[key];
    if (values == null) return;
    values.remove(value.toString());
    if (values.isEmpty) _map.remove(key);
  }

  @override
  void removeAll(String name) => _map.remove(name.toLowerCase());

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map.remove(name.toLowerCase());
    add(name, value);
  }

  @override
  String? value(String name) {
    final values = _map[name.toLowerCase()];
    if (values == null || values.isEmpty) return null;
    if (values.length > 1) {
      throw HttpException('More than one value for header $name');
    }
    return values.first;
  }

  DateTime? _parseDate(String name) {
    final v = _map[name]?.firstOrNull;
    if (v == null) return null;
    try {
      return HttpDate.parse(v);
    } catch (_) {
      return null;
    }
  }

  void _setDate(String name, DateTime? value) {
    if (value == null) {
      removeAll(name);
    } else {
      set(name, HttpDate.format(value.toUtc()));
    }
  }
}
