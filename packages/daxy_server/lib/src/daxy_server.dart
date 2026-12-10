import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_http_proxy/daxy_http_proxy.dart' as http_proxy;
import 'package:daxy_server/daxy_server.dart';
import 'package:json_rpc_2/error_code.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:template_expressions/template_expressions.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// The central orchestrator of the daxy_server.
///
/// [DaxyServer] owns the interceptor, persistence, and variable repositories plus
/// logging, and opens an [HttpServer] bound to a WebSocket (default port 5433)
/// as well as an optional [http_proxy.ProxyServer] (default port 8888).
/// As peers connect it registers `attach`, creating a [DaxyApplication] or
/// [DaxyGui] based on the [AttachType]. It implements the full proxy flow in
/// [_onRequest] and keeps the GUI in sync via notifications.
class DaxyServer({
  required InterceptorFactory intersceptorFactory,
  Logger? logger,

  /// Wires the logging output.
  required final LoggingService _loggingService,
  required PersistenceFactory persistenceFactory,
  required VariableFactory variableFactory,
}) {
  this : _logger = logger ?? Logger('DaxyServer') {
    // Build the repositories from their factories; the persistence repository is
    // wired to [_onPersistenceChanged] so disk changes flow through the server.
    _interceptor = intersceptorFactory();
    _persistence = persistenceFactory(onChanged: _onPersistenceChanged);
    _variable = variableFactory();
  }

  /// All currently attached headless client peers.
  final List<DaxyHeadless> _headlessClients = [];

  /// Repository of active interceptors and their template context.
  late final InterceptorRepository _interceptor;

  /// Server logger used throughout.
  final Logger _logger;

  /// Repository that reads/writes interceptors and variables to disk.
  late final PersistenceRepository _persistence;

  /// Repository of standard and transient variables.
  late final VariableRepository _variable;

  /// The currently attached application peer, if any.
  DaxyApplication? _application;

  /// The currently attached GUI peer, if any.
  DaxyGui? _gui;

  /// Request filter rules that disable logging and client notifications.
  List<RequestFilterRule>? _ignore;

  /// The underlying HTTP/HTTPS proxy server, or null when not running.
  http_proxy.ProxyServer? _proxyServer;

  /// Request filter rules that restrict logging and client notifications.
  List<RequestFilterRule>? _record;

  /// The underlying HTTP/WebSocket server, or null when not serving.
  HttpServer? _server;

  /// The currently attached [DaxyGui], if any.
  DaxyGui? get gui => _gui;

  /// All currently attached [DaxyHeadless] clients.
  List<DaxyHeadless> get headlessClients => List.unmodifiable(_headlessClients);

  /// The running [http_proxy.ProxyServer], if any.
  http_proxy.ProxyServer? get proxyServer => _proxyServer;

  /// Tears down all repositories, peers, and the underlying servers.
  void dispose() {
    _interceptor.dispose();
    _loggingService.dispose();
    _persistence.dispose();
    _variable.dispose();

    _application?.dispose();
    _gui?.dispose();
    for (final headless in _headlessClients) {
      headless.dispose();
    }
    _headlessClients.clear();
    final proxy = _proxyServer;
    _proxyServer = null;
    if (proxy != null) {
      unawaited(proxy.stop());
    }
    _server?.close();
    _server = null;
  }

  /// Sends an RPC request that requires a response exclusively to the attached
  /// [DaxyGui] (never to headless clients).
  ///
  /// Returns `null` immediately when no GUI is attached so the caller can
  /// proceed with the request unmodified.
  Future<Y?> requestGui<X extends Jsonable, Y extends Jsonable>(
    RpcMethod<X, Y> method,
    X params,
  ) async {
    final gui = _gui;
    if (gui == null) {
      return null;
    }

    return method.send(gui.peer, params);
  }

  /// Starts serving on the given [address] and [port], and optionally starts the
  /// HTTP/HTTPS proxy on [proxyPort] when non-null.
  ///
  /// Initializes the repositories, binds an [HttpServer] upgraded to a WebSocket,
  /// and for each new peer registers the `attach` handler that creates the
  /// appropriate [DaxyApplication] or [DaxyGui].
  Future<HttpServer> serve({
    InternetAddress? address,
    http_proxy.CertificateAuthority? ca,
    List<RequestFilterRule>? ignore,
    int port = 5433,
    int? proxyPort = 8888,
    List<RequestFilterRule>? record,
  }) async {
    _ignore = ignore;
    _record = record;
    await _interceptor.initialize();
    await _loggingService.initialize();
    await _persistence.initialize();

    // Replace any existing server so serve() is idempotent.
    await _server?.close();
    _server = null;
    await _proxyServer?.stop();
    _proxyServer = null;
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4);

    // Default to the first local IPv4 address when none was supplied.
    address ??= list.first.addresses.first;
    final server = await HttpServer.bind('0.0.0.0', port);
    _logger.info('Listening on: ws://${address.address}:$port...');

    if (proxyPort != null) {
      final resolvedCa = ca ?? http_proxy.CertificateHelper.loadCa().$1;
      final proxyServer = http_proxy.ProxyServer(
        http_proxy.ProxyServerConfig(
          address: InternetAddress.anyIPv4,
          ca: resolvedCa,
          interceptors: [_DaxyHttpProxyInterceptor(this)],
          port: proxyPort,
        ),
      );
      await proxyServer.start();
      _proxyServer = proxyServer;
      _logger.info(
        'HTTP proxy listening on: http://${address.address}:${proxyServer.port}...',
      );
    }

    // Upgrade incoming HTTP connections to WebSockets and hand each to a peer.
    final connectedChannels = server
        .transform(WebSocketTransformer())
        .map(IOWebSocketChannel.new);
    connectedChannels.listen(
      (WebSocketChannel socket) async {
        final peer = Peer(socket.cast<String>());

        // Set once an application or GUI is attached; invoked when that peer closes.
        void Function()? onDisconnect;
        RpcMethod.attach.listen(peer, (params) async {
          _logger.info(
            '${params.type.name.toUpperCase()} connected: ${params.name}',
          );

          // Attaching a client of a type replaces (and disposes) any previously
          // attached client of the same type.
          switch (params.type) {
            case AttachType.application:
              _application?.dispose();
              late final DaxyApplication application;
              application = DaxyApplication(
                onRequest: _onRequest,
                peer: peer,
                server: this,
              );
              onDisconnect = () {
                if (_application == application) {
                  _logger.info('Application disconnected');
                  _application = null;
                }
              };
              _application = application;
              application.initialize();
              break;
            case AttachType.gui:
              _gui?.dispose();
              _gui = null;
              late final DaxyGui gui;
              gui = DaxyGui(
                interceptorRepository: _interceptor,
                peer: peer,
                persistenceRepository: _persistence,
                variableRepository: _variable,
              );
              _gui = gui;
              onDisconnect = () {
                if (_gui == gui) {
                  _logger.info('GUI disconnected');
                  _gui = null;
                }
              };

              gui.initialize();

              // Replay every persisted collection to the newly attached GUI so its
              // state matches what is on disk.
              for (final collection in PersistCollection.values) {
                await _persistence.readAll(collection: collection);
              }
              break;
            case AttachType.headless:
              final headless = DaxyHeadless(peer: peer);
              _headlessClients.add(headless);
              onDisconnect = () {
                if (_headlessClients.remove(headless)) {
                  _logger.info('Headless client disconnected');
                }
              };

              headless.initialize();

              for (final collection in PersistCollection.values) {
                await _persistence.readAll(collection: collection);
              }
              break;
          }
          return params;
        });

        // Wait for this peer's connection to close, then run its disconnect hook.
        try {
          await peer.listen();
        } catch (e, stack) {
          _logger.warning('Peer connection error', e, stack);
        } finally {
          if (onDisconnect != null) {
            onDisconnect!();
          }
        }
      },
      onError: (Object e, StackTrace s) {
        _logger.warning('WebSocket server error', e, s);
      },
    );
    _server = server;

    return server;
  }

  /// Sends response-phase notifications and evaluates any transient variables
  /// defined on [interceptor].
  void _finalizeResponsePhase({
    required ProxyInterceptor? interceptor,
    bool notify = true,
    required bool notifyIntercepted,
    required DaxyProxyEntry originalRequest,
    required DaxyProxyEntry response,
  }) {
    if (notify) {
      if (notifyIntercepted && interceptor != null) {
        _notifyAll(
          RpcNotification.intercepted,
          InterceptedParams(
            interceptorId: interceptor.id,
            requestId: originalRequest.id,
          ),
        );
      }
      _notifyAll(
        RpcNotification.onResponse,
        response.copyWith(id: originalRequest.id),
      );
    }

    // An interceptor may define transient variables; evaluate each against the
    // final context and hand them off to [_onTransientVariablesChanged].
    if (interceptor != null && interceptor.variables.isNotEmpty) {
      final vars = <String, dynamic>{};

      for (final entry in interceptor.variables.entries) {
        final value = Template(entry.value).evaluate(
          context: InterceptorContext(
            request: originalRequest,
            response: response,
            templateContext: _interceptor.templateContext,
            vars: _variable.variables,
          ).asContext(),
        );

        vars[entry.key] = value;
      }

      _onTransientVariablesChanged(vars, notify: notify);
    }
  }

  /// Returns `true` when [method] and [uri] should be ignored (no logging and
  /// no notifications to attached clients).
  bool _isRequestIgnored({required String method, required Uri uri}) {
    final url = uri.toString();
    final ignore = _ignore;
    if (ignore != null &&
        ignore.any((rule) => rule.matches(method: method, url: url))) {
      return true;
    }
    final record = _record;
    if (record != null && record.isNotEmpty) {
      return !record.any((rule) => rule.matches(method: method, url: url));
    }
    return false;
  }

  /// Sends [notification] with [params] to the attached [DaxyGui] (if any) and
  /// all attached [DaxyHeadless] clients.
  void _notifyAll<T extends Jsonable>(
    RpcNotification<T> notification,
    T params,
  ) {
    final gui = _gui;
    if (gui != null) {
      notification.send(gui.peer, params);
    }

    for (final headless in _headlessClients) {
      notification.send(headless.peer, params);
    }
  }

  /// Handles a persistence change (from a disk watch) by reloading the affected
  /// repository and forwarding a read-all notification to the attached GUI.
  void _onPersistenceChanged(
    PersistCollection collection,
    Map<String, dynamic> entries,
  ) {
    _logger.finest(
      'Notification received to reload persistence for: $collection',
    );
    switch (collection) {
      case PersistCollection.ignore:
        // Ignore patterns only control GUI display; the server still processes
        // every request normally.
        break;
      case PersistCollection.interceptor:
        _interceptor.reload(entries);
        break;
      case PersistCollection.variable:
        _variable.reload(entries);
        break;
    }

    // Keep all attached clients in sync with what was reloaded from disk.
    _notifyAll(
      RpcNotification.onPersistenceChanged,
      PersistenceParams(
        collection: collection,
        mode: PersistMode.readAll,
        value: entries,
      ),
    );
  }

  /// Implements the full proxy flow for a single forwarded request.
  ///
  /// Notifies the GUI of the request (and any matching interceptor), and if the
  /// request interceptor did not short-circuit with a response, calls the
  /// application via `onExecute` for the real response and runs the response
  /// interceptor. Any interceptor may also create transient variables. Known
  /// conditions surface as specific [RpcException]s; everything else is wrapped
  /// as [SERVER_ERROR].
  Future<DaxyProxyEntry> _onRequest(ProxyParams params) async {
    try {
      final request = params.request;
      final ignored = _isRequestIgnored(
        method: request.method,
        uri: request.uri,
      );

      final (effectiveReq, shortCircuitRes, reqInter) =
          await _processRequestPhase(request, notify: !ignored);

      if (shortCircuitRes != null) {
        return shortCircuitRes;
      }

      final peer = _application?.peer;
      if (peer == null) {
        throw RpcException(
          RpcErrorCode.noApplicationConnected.index,
          'No application connected to handle request: [${request.method}] ${request.uri}',
        );
      }

      final appRes = await RpcMethod.onExecute.send(
        peer,
        params.copyWith(request: effectiveReq),
      );

      final (res, _) = await _processResponsePhase(
        effectiveRequest: effectiveReq,
        notify: !ignored,
        originalRequest: request,
        requestInterceptor: reqInter,
        response: appRes,
      );

      return res;
    } on RpcException catch (_) {
      // Preserve specific RPC error codes instead of re-wrapping them.
      rethrow;
    } catch (e, stack) {
      throw RpcException(SERVER_ERROR, '$e\n$stack');
    }
  }

  /// Records transient variables created by an interceptor and notifies all
  /// attached clients when [notify] is `true`.
  void _onTransientVariablesChanged(
    Map<String, dynamic> vars, {
    bool notify = true,
  }) {
    _variable.updateTransient(vars);
    if (notify) {
      _notifyAll(
        RpcNotification.onTransientVariablesChanged,
        TransientVariablesParams(variables: vars),
      );
    }
  }

  /// Runs the request-phase interceptor logic and client notifications for
  /// [request].
  ///
  /// If a request interceptor short-circuits with a response, this also runs
  /// [_finalizeResponsePhase] (sending `onResponse` to attached clients and
  /// evaluating transient variables) before returning the short-circuit
  /// response.
  Future<(DaxyProxyEntry, DaxyProxyEntry?, ProxyInterceptor?)>
  _processRequestPhase(DaxyProxyEntry request, {bool notify = true}) async {
    var (req, res, inter) = await _interceptor.applyRequestInterceptor(
      request: request,
      variables: _variable.variables,
    );

    if (inter == null && notify && _headlessClients.isNotEmpty) {
      final headlessInter = await _queryHeadlessInterceptors(request: request);
      if (headlessInter != null) {
        inter = headlessInter;
        (req, res) = await _interceptor.applyResponder(
          interceptor: headlessInter,
          request: request,
          response: null,
          variables: _variable.variables,
        );
      }
    }

    final effectiveReq = req ?? request;
    if (notify) {
      // Tell all attached clients about the (possibly rewritten) request and, if
      // an interceptor matched, that the request was intercepted.
      _notifyAll(RpcNotification.onRequest, effectiveReq);
      if (inter != null) {
        _notifyAll(
          RpcNotification.intercepted,
          InterceptedParams(interceptorId: inter.id, requestId: request.id),
        );
      }
    }

    if (res != null) {
      _finalizeResponsePhase(
        interceptor: inter,
        notify: notify,
        notifyIntercepted: false,
        originalRequest: request,
        response: res,
      );
    }

    return (effectiveReq, res, inter);
  }

  /// Runs the response-phase interceptor logic, GUI notifications, and transient
  /// variable evaluation for [response].
  Future<(DaxyProxyEntry, ProxyInterceptor?)> _processResponsePhase({
    required DaxyProxyEntry effectiveRequest,
    bool notify = true,
    required DaxyProxyEntry originalRequest,
    required ProxyInterceptor? requestInterceptor,
    required DaxyProxyEntry response,
  }) async {
    var (_, interceptedRes, resInter) = await _interceptor
        .applyResponseInterceptor(
          request: effectiveRequest,
          response: response,
          variables: _variable.variables,
        );

    if (resInter == null && notify && _headlessClients.isNotEmpty) {
      final headlessInter = await _queryHeadlessInterceptors(
        request: effectiveRequest,
        response: response,
      );
      if (headlessInter != null) {
        resInter = headlessInter;
        final (_, headlessRes) = await _interceptor.applyResponder(
          interceptor: headlessInter,
          request: effectiveRequest,
          response: response,
          variables: _variable.variables,
        );
        interceptedRes = headlessRes ?? response;
      }
    }

    final finalRes = interceptedRes ?? response;
    final activeInter = resInter ?? requestInterceptor;

    _finalizeResponsePhase(
      interceptor: activeInter,
      notify: notify,
      notifyIntercepted: resInter != null,
      originalRequest: originalRequest,
      response: finalRes,
    );

    return (finalRes, resInter);
  }

  /// Queries connected [DaxyHeadless] clients in order for an interceptor
  /// matching [request] (and [response] during the response phase).
  ///
  /// Returns the first non-null [ProxyInterceptor] provided by a headless
  /// client, or `null` if no headless client intercepted the request/response.
  /// Returned interceptors are never persisted on the server.
  Future<ProxyInterceptor?> _queryHeadlessInterceptors({
    required DaxyProxyEntry request,
    DaxyProxyEntry? response,
  }) async {
    final params = InterceptParams(request: request, response: response);
    for (final headless in List<DaxyHeadless>.from(_headlessClients)) {
      try {
        final result = await RpcMethod.onIntercept.send(headless.peer, params);
        if (result.interceptor != null) {
          return result.interceptor;
        }
      } catch (e, stack) {
        _logger.warning(
          'Error querying headless client for interceptor',
          e,
          stack,
        );
      }
    }
    return null;
  }
}

class _DaxyHttpProxyInterceptor(final DaxyServer _server)
    extends http_proxy.ProxyInterceptor {
  final _requestStates =
      Expando<
        ({
          DaxyProxyEntry effectiveRequest,
          bool ignored,
          DaxyProxyEntry originalRequest,
          ProxyInterceptor? requestInterceptor,
        })
      >();

  @override
  Future<http_proxy.ProxyRequest> onRequest(
    http_proxy.ProxyRequest request,
  ) async {
    final daxyRequest = _toDaxyRequest(request);
    final ignored = _server._isRequestIgnored(
      method: request.method,
      uri: request.url,
    );
    final (effectiveReq, shortCircuitRes, reqInter) = await _server
        ._processRequestPhase(daxyRequest, notify: !ignored);

    if (shortCircuitRes != null) {
      return http_proxy.ProxyRequest(
        body: request.body,
        headers: request.headers,
        method: request.method,
        response: _toProxyResponse(shortCircuitRes),
        silent: ignored,
        url: request.url,
      );
    }

    final proxyReq = reqInter != null
        ? _toProxyRequest(request, effectiveReq, silent: ignored)
        : http_proxy.ProxyRequest(
            body: request.body,
            headers: request.headers,
            method: request.method,
            silent: ignored,
            url: request.url,
          );

    _requestStates[proxyReq] = (
      effectiveRequest: effectiveReq,
      ignored: ignored,
      originalRequest: daxyRequest,
      requestInterceptor: reqInter,
    );

    return proxyReq;
  }

  @override
  Future<http_proxy.ProxyResponse> onResponse(
    http_proxy.ProxyRequest request,
    http_proxy.ProxyResponse response,
  ) async {
    final state = _requestStates[request];
    final originalRequest = state?.originalRequest ?? _toDaxyRequest(request);
    final effectiveRequest = state?.effectiveRequest ?? originalRequest;
    final requestInterceptor = state?.requestInterceptor;
    final ignored =
        state?.ignored ??
        _server._isRequestIgnored(method: request.method, uri: request.url);

    final daxyResponse = _toDaxyResponse(effectiveRequest, response);
    final (finalRes, resInter) = await _server._processResponsePhase(
      effectiveRequest: effectiveRequest,
      notify: !ignored,
      originalRequest: originalRequest,
      requestInterceptor: requestInterceptor,
      response: daxyResponse,
    );

    if (resInter != null) {
      return _toProxyResponse(finalRes, fallbackStatus: response.statusCode);
    }

    return response;
  }

  String _decodeBody(List<int> bytes, String? contentType) {
    if (bytes.isEmpty) {
      return '';
    }
    try {
      final decoded = utf8.decode(bytes);
      if (contentType?.toLowerCase().startsWith('application/json') == true) {
        try {
          return const JsonEncoder.withIndent('  ')
              .convert(json.decode(decoded));
        } catch (_) {
          return decoded;
        }
      }
      return decoded;
    } catch (_) {
      return base64.encode(bytes);
    }
  }

  List<int> _encodeBody(dynamic body) {
    if (body == null) {
      return <int>[];
    }
    if (body is List<int>) {
      return body;
    }
    if (body is Map || body is List) {
      return utf8.encode(json.encode(body));
    }
    final str = body.toString();
    if (str.isEmpty) {
      return <int>[];
    }
    return utf8.encode(str);
  }

  Map<String, String> _headersToMap(HttpHeaders headers) {
    final map = <String, String>{};
    headers.forEach((name, values) {
      map[name.toLowerCase()] = values.join(', ');
    });
    return map;
  }

  DaxyProxyEntry _toDaxyRequest(http_proxy.ProxyRequest request) {
    final headers = _headersToMap(request.headers);
    final rawBody = request.body;
    final String? body;
    if (rawBody == null || rawBody.isEmpty) {
      body = null;
    } else {
      body = _decodeBody(rawBody, headers['content-type']);
    }

    return DaxyProxyEntry(
      context: {'headers': headers, 'body': body},
      method: request.method,
      plugin: 'http',
      uri: request.url,
    );
  }

  DaxyProxyEntry _toDaxyResponse(
    DaxyProxyEntry request,
    http_proxy.ProxyResponse response,
  ) {
    final headers = _headersToMap(response.headers);
    final body = _decodeBody(response.body, headers['content-type']);

    return DaxyProxyEntry(
      context: {
        'body': body,
        'headers': headers,
        'status': response.statusCode,
      },
      id: request.id,
      method: request.method,
      plugin: 'http',
      uri: request.uri,
    );
  }

  http_proxy.ProxyRequest _toProxyRequest(
    http_proxy.ProxyRequest original,
    DaxyProxyEntry entry, {
    bool silent = false,
  }) {
    final rawHeaders = entry.context['headers'];
    final headers = rawHeaders is Map
        ? http_proxy.ProxyHttpHeaders.fromMap(rawHeaders)
        : original.headers;
    final bodyBytes = _encodeBody(entry.context['body']);
    if (rawHeaders is Map) {
      headers.removeAll('content-length');
      if (bodyBytes.isNotEmpty) {
        headers.contentLength = bodyBytes.length;
      }
    }

    return http_proxy.ProxyRequest(
      body: bodyBytes,
      headers: headers,
      method: entry.method,
      silent: silent,
      url: entry.uri,
    );
  }

  http_proxy.ProxyResponse _toProxyResponse(
    DaxyProxyEntry entry, {
    int fallbackStatus = 200,
  }) {
    final rawHeaders = entry.context['headers'];
    final headers = rawHeaders is Map
        ? http_proxy.ProxyHttpHeaders.fromMap(rawHeaders)
        : http_proxy.ProxyHttpHeaders();
    final bodyBytes = _encodeBody(entry.context['body']);

    // Interceptor bodies are plain (uncompressed) bytes, so strip any upstream
    // content-encoding / transfer-encoding headers and set an accurate length.
    headers.removeAll('content-encoding');
    headers.removeAll('transfer-encoding');
    headers.removeAll('content-length');
    headers.contentLength = bodyBytes.length;

    final rawStatus = entry.context['status'];
    final statusCode = switch (rawStatus) {
      int() => rawStatus,
      num() => rawStatus.toInt(),
      String() => int.tryParse(rawStatus) ?? fallbackStatus,
      _ => fallbackStatus,
    };

    return http_proxy.ProxyResponse(
      body: bodyBytes,
      headers: headers,
      statusCode: statusCode,
    );
  }
}
