import 'dart:async';

import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Base headless client that maintains a WebSocket RPC connection to the Daxy
/// server with automatic reconnects.
///
/// Subclasses can extend [DaxyHeadlessClient] and override [onIntercept] to
/// dynamically provide [ProxyInterceptor]s when connected without persisting
/// them on the server, and optionally override the notification callbacks
/// ([onRequest], [onResponse], [onIntercepted], [onPersistenceChanged],
/// [onTransientVariablesChanged]) to observe server traffic.
class DaxyHeadlessClient({
  Logger? logger,

  /// The name reported to the server when attaching as a headless client.
  final String name = '<headless>',

  /// The delay to wait before retrying a dropped connection.
  final Duration reconnectTime = const Duration(seconds: 1),
  Uri? uri,
}) {
  this
    : _logger = logger ?? Logger('DaxyHeadlessClient'),
      uri = uri ?? Uri.parse('ws://localhost:5433');

  /// The WebSocket endpoint of the Daxy server.
  final Uri uri;

  final Logger _logger;
  Peer? _peer;
  var _wantConnection = false;

  /// Whether this client currently has an active RPC peer.
  bool get isConnected => _peer != null;

  /// Opens and maintains the WebSocket connection to the Daxy server.
  ///
  /// Runs an auto-reconnect loop while [disconnect] has not been called: opens a
  /// socket, registers RPC handlers and notification listeners, attaches with
  /// [AttachType.headless], and awaits the peer until the connection closes.
  void connect() async {
    _wantConnection = true;
    while (_wantConnection) {
      try {
        // ignore: unawaited_futures
        _peer?.close();

        final socket = WebSocketChannel.connect(uri);
        final peer = Peer(socket.cast<String>());
        _logger.info('Connected to Daxy...');

        _peer = peer;

        RpcMethod.onIntercept.listen(peer, (InterceptParams params) async {
          final interceptor = await onIntercept(
            request: params.request,
            response: params.response,
          );
          return InterceptResponse(interceptor: interceptor);
        });

        RpcNotification.onRequest.listen(peer, onRequest);
        RpcNotification.onResponse.listen(peer, onResponse);
        RpcNotification.intercepted.listen(peer, onIntercepted);
        RpcNotification.onPersistenceChanged.listen(peer, onPersistenceChanged);
        RpcNotification.onTransientVariablesChanged.listen(
          peer,
          onTransientVariablesChanged,
        );

        final future = peer.listen();

        await RpcMethod.attach.send(
          peer,
          AttachParams(name: name, type: AttachType.headless),
        );
        onConnected();

        await future;
      } catch (e, stack) {
        _logger.info('Exception caught within connection to proxy', e, stack);
      } finally {
        if (_peer != null) {
          _peer = null;
          onDisconnected();
        }
      }

      if (_wantConnection) {
        await Future.delayed(reconnectTime);
      }
    }
  }

  /// Stops the reconnection loop and closes the active connection.
  Future<void> disconnect() async {
    _wantConnection = false;
    final peer = _peer;
    _peer = null;
    await peer?.close();
  }

  /// Called after the client successfully attaches to the server.
  void onConnected() {}

  /// Called when the connection to the server closes.
  void onDisconnected() {}

  /// Called by the server to ask whether this headless client wants to
  /// intercept [request] (and [response], when in the response phase).
  ///
  /// Return a [ProxyInterceptor] to intercept, or `null` to indicate that this
  /// client did not intercept the request/response.
  FutureOr<ProxyInterceptor?> onIntercept({
    required DaxyProxyEntry request,
    DaxyProxyEntry? response,
  }) => null;

  /// Called when the server notifies headless clients that a request was
  /// intercepted.
  void onIntercepted(InterceptedParams params) {}

  /// Called when persisted data on the server changes.
  void onPersistenceChanged(PersistenceParams params) {}

  /// Called when the server notifies headless clients of a proxied request.
  void onRequest(DaxyProxyEntry request) {}

  /// Called when the server notifies headless clients of a proxied response.
  void onResponse(DaxyProxyEntry response) {}

  /// Called when transient variables on the server change.
  void onTransientVariablesChanged(TransientVariablesParams params) {}
}
