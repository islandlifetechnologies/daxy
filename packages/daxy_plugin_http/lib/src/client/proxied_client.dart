import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

/// An `http.Client` that routes every request through a [DaxyClient].
///
/// Instead of making its own network calls, [ProxiedClient] hands each request
/// to the Daxy server via [DaxyClient.proxy].  The server can let an
/// interceptor answer the request or, when nothing matches, call back to the
/// `onExecute` callback supplied here so the real call is performed by
/// [_baseClient].  This lets an existing `package:http` program be observed or
/// rewritten by Daxy without changing its call sites.
class ProxiedClient({
  http.Client? baseClient,
  /// The application-side client that forwards requests to the Daxy server.
  required final DaxyClient _client,
  /// The plugin name recorded on each [DaxyProxyEntry], used by the server to
  /// attribute requests to this plugin.
  final String _plugin = 'http',
}) implements http.Client {
  this : _baseClient = baseClient ?? http.Client();

  static final _logger = Logger('ProxiedClient');

  /// The client that performs the real network call when the server asks for a
  /// live execution via `onExecute`.
  final http.Client _baseClient;

  /// No-op: the underlying [_baseClient] is owned by the caller and closed
  /// through it.
  @override
  void close() {}

  @override
  Future<http.Response> delete(
    Uri url, {
    Object? body,
    Encoding? encoding,
    Map<String, String>? headers,
  }) => _withProxy('DELETE', url, body: body, headers: headers);

  @override
  Future<http.Response> get(Uri url, {Map<String, String>? headers}) =>
      _withProxy('GET', url, headers: headers);

  @override
  Future<http.Response> head(Uri url, {Map<String, String>? headers}) =>
      _withProxy('HEAD', url, headers: headers);

  @override
  Future<http.Response> patch(
    Uri url, {
    Object? body,
    Encoding? encoding,
    Map<String, String>? headers,
  }) => _withProxy('PATCH', url, body: body, headers: headers);

  @override
  Future<http.Response> post(
    Uri url, {
    Object? body,
    Encoding? encoding,
    Map<String, String>? headers,
  }) => _withProxy('POST', url, body: body, headers: headers);

  @override
  Future<http.Response> put(
    Uri url, {
    Object? body,
    Encoding? encoding,
    Map<String, String>? headers,
  }) => _withProxy('PUT', url, body: body, headers: headers);

  /// Unsupported: streaming helpers that return a `String`/`Uint8List` directly
  /// are not routed through the proxy; callers should use [get] and friends.
  @override
  Future<String> read(Uri url, {Map<String, String>? headers}) {
    throw UnsupportedError('[HttpHandler]: read() is not supported.');
  }

  /// Unsupported: see [read].
  @override
  Future<Uint8List> readBytes(Uri url, {Map<String, String>? headers}) {
    throw UnsupportedError('[HttpHandler]: readBytes() is not supported.');
  }

  /// Handles streamed requests by first draining the request body into a single
  /// value, then routing it through [_withProxy] and re-wrapping the response
  /// as a [http.StreamedResponse].
  ///
  /// A streamed request does not expose its body as a single object, so the
  /// chunks are concatenated into bytes.  When the request's content type is
  /// JSON, those bytes are decoded back to a `String` so the body travels as
  /// text rather than binary.
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    dynamic body;
    final list = await request.finalize().toList();
    final bytes = <int>[];
    for (final l in list) {
      bytes.addAll(l);
    }
    body = bytes;
    try {
      if (request.headers['content-type']?.contains('application/json') ==
          true) {
        body = utf8.decode(bytes);
      }
    } catch (e, stack) {
      _logger.severe('Unable to decode body', e, stack);
    }
    final response = await _withProxy(
      request.method,
      request.url,
      body: body,
      headers: request.headers,
    );

    return http.StreamedResponse(
      Stream.fromIterable([response.bodyBytes.toList()]),
      contentLength: response.contentLength,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
      request: request,
      response.statusCode,
    );
  }

  /// Builds a [DaxyProxyEntry] for [method]/[url], sends it through
  /// [_client.proxy] with an `onExecute` callback that performs the real call,
  /// and converts the server's response back into an [http.Response].
  ///
  /// The request body is normalized into a single string before being placed
  /// into the entry's context: a `String` is kept as-is, a `Map`/`List` is
  /// JSON-encoded, and binary bodies ([List<int>]/[Uint8List]) are
  /// base64-encoded so they survive JSON transport.  The `onExecute` callback
  /// performs the live call against [_baseClient] and packages the response
  /// back into a [DaxyProxyEntry], keeping JSON bodies pretty-printed, text
  /// bodies as-is, and anything else base64-encoded.
  Future<http.Response> _withProxy(
    String method,
    Uri url, {
    Object? body,
    Map<String, String>? headers,
  }) async {
    // Normalize the outgoing body to a string the server can carry: text stays
    // as text, structured data becomes JSON, and binary becomes base64.
    final encoded = body is String
        ? body
        : (body is Map || body is List
              ? json.encode(body)
              : body is List<int>
              ? base64.encode(body)
              : body is Uint8List
              ? base64.encode(body)
              : body?.toString());

    final req = DaxyProxyEntry(
      context: {'headers': headers, 'body': encoded},

      id: const Uuid().v4(),
      method: method,
      plugin: _plugin,
      timestamp: clock.now(),
      uri: url,
    );

    final response = await _client.proxy(
      onExecute: () async {
        http.Response res;

        // Perform the real network call for this method.
        switch (method.toUpperCase()) {
          case 'DELETE':
            res = await _baseClient.delete(url, headers: headers);
            break;
          case 'GET':
            res = await _baseClient.get(url, headers: headers);
            break;
          case 'HEAD':
            res = await _baseClient.head(url, headers: headers);
            break;
          case 'PATCH':
            res = await _baseClient.patch(url, body: body, headers: headers);
            break;
          case 'POST':
            res = await _baseClient.post(url, body: body, headers: headers);
            break;
          case 'PUT':
            res = await _baseClient.put(url, body: body, headers: headers);
            break;
          default:
            throw Exception('Unsupported method: $method');
        }

        // NOTE: the response content type is read from the header key
        // 'content/type', but the standard key is 'content-type' (used for the
        // request body above). This is almost certainly a typo: because the
        // header is never present, `contentType` always falls back to
        // 'application/json', so non-JSON responses may be misclassified. The
        // code is left unchanged here; fix by using 'content-type'.
        final contentType = res.headers['content/type'] ?? 'application/json';
        var resBody = '';

        // Package the response body for transport: JSON is pretty-printed for
        // readability, text is kept as-is, and anything else is base64-encoded.
        if (contentType.startsWith('application/json')) {
          try {
            resBody = JsonEncoder.withIndent(
              '  ',
            ).convert(json.decode(res.body));
          } catch (_) {
            resBody = res.body;
          }
        } else if (contentType.startsWith('text/')) {
          resBody = res.body;
        } else {
          resBody = base64Encode(res.bodyBytes);
        }

        return DaxyProxyEntry(
          context: {
            'status': res.statusCode,
            'headers': res.headers,
            'body': resBody,
          },
          method: method,
          plugin: _plugin,
          uri: url,
        );
      },
      request: req,
    );

    return http.Response(
      response.context['body'],
      response.context['status'],
      headers: SplayTreeMap<String, String>.from(
        response.context['headers'] ?? const {},
      ),
    );
  }
}
