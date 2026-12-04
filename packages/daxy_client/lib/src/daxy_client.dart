import 'dart:async';

import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// The application-side client that bridges an application to the Daxy server
/// over a WebSocket RPC channel.
///
/// The client keeps a [Peer] connection to the server open and, on demand,
/// routes proxied requests through it.  When no interceptor on the server can
/// answer a request, the server calls back to the application via the
/// `onExecute` RPC method so the application can perform the real work; the
/// callback for that request is looked up by the request's [DaxyProxyEntry.id]
/// (a UUID) in [_callbacks].
class DaxyClient({
  /// The name reported to the server when this client attaches, used only for
  /// logging and display.
  final String application = '<unknown>',
  Logger? logger,

  /// The delay to wait before retrying a dropped connection.
  final Duration reconnectTime = const Duration(seconds: 1),
  Uri? uri,
}) {
  this
    : _logger = logger ?? Logger('DaxyClient'),
      uri = uri ?? Uri.parse('ws://localhost:5433');

  /// The WebSocket endpoint of the Daxy server.
  final Uri uri;

  /// Pending `onExecute` callbacks keyed by the [DaxyProxyEntry.id] (UUID) of
  /// the request that needs a live execution.
  ///
  /// [proxy] registers the application's callback under the request's id before
  /// sending the `proxy` RPC, so when the server later calls back with the same
  /// id the matching real-work callback can be invoked and then removed.  This
  /// map is what correlates a server-initiated `onExecute` call with the
  /// request the application originally sent.
  final Map<String, Future<DaxyProxyEntry> Function()> _callbacks = {};
  final Logger _logger;

  /// The active RPC peer to the server, or `null` while (re)connecting.
  Peer? _peer;

  /// Whether the reconnection loop in [connect] should keep retrying.  Flipped
  /// to `false` by [disconnect] to break out of the loop.
  var _wantConnection = false;

  /// Opens and maintains the WebSocket connection to the Daxy server.
  ///
  /// This method runs an auto-reconnect loop: while [_wantConnection] is true
  /// it opens a socket, registers the `onExecute` listener, attaches itself to
  /// the server, and then awaits the peer.  When that await completes (the
  /// connection dropped) or throws, the loop waits [reconnectTime] and tries
  /// again, so a transient server restart does not permanently lose the
  /// connection.  The loop only exits when [disconnect] clears [_wantConnection].
  void connect() async {
    _wantConnection = true;
    while (_wantConnection) {
      try {
        // Close any peer left over from a previous attempt before opening a
        // fresh socket.
        // ignore: unawaited_futures
        _peer?.close();

        final socket = WebSocketChannel.connect(uri);
        final peer = Peer(socket.cast<String>());
        _logger.info('Connected to Daxy...');

        _peer = peer;

        // Handle the server's callback asking this application to perform the
        // real execution of a request.  The server identifies the request by
        // its UUID, which is the key used to find the matching callback.
        RpcMethod.onExecute.listen(peer, (ProxyParams params) async {
          final uuid = params.request.id;
          final callback = _callbacks[uuid];

          if (callback == null) {
            throw RpcException(
              RpcErrorCode.noExecuteForIndex.index,
              'No execute callback registered for index: $uuid',
            );
          }

          // Invoke once, then drop the callback so it cannot fire twice.
          _callbacks.remove(uuid);
          final result = await callback();

          return result;
        });

        // Await the peer so that this iteration blocks until the connection is
        // torn down; that is what drives the reconnect loop above.
        final future = peer.listen();

        // Tell the server this application is attaching.  The server
        // disconnects any previously attached application first, so this makes
        // this client the sole application for subsequent request handling.
        await RpcMethod.attach.send(
          peer,
          AttachParams(name: application, type: AttachType.application),
        );

        await future;
      } catch (e, stack) {
        _logger.info('Exceeption caught within connection to proxy', e, stack);
      }

      if (_wantConnection) {
        await Future.delayed(reconnectTime);
      }
    }
  }

  /// Stops the reconnection loop and tears down the connection, discarding any
  /// pending `onExecute` callbacks.
  Future<void> disconnect() async {
    _wantConnection = false;
    _callbacks.clear();
    await _peer?.close();
    _peer = null;
  }

  /// Routes a [request] through the Daxy server.
  ///
  /// The [onExecute] callback supplied by the caller performs the actual work
  /// (for example, the real HTTP call) and is registered under [request]'s id
  /// so the server can invoke it via `onExecute` when no interceptor answers.
  /// The callback is always removed afterwards, whether or not the request
  /// resolves, to avoid leaking entries in [_callbacks].
  Future<DaxyProxyEntry> proxy({
    required Future<DaxyProxyEntry> Function() onExecute,
    required DaxyProxyEntry request,
  }) async {
    _callbacks[request.id] = onExecute;
    try {
      final result = await _peer?.sendRequest(
        RpcMethod.proxy.name,
        ProxyParams(request: request).toJson(),
      );

      if (result == null) {
        throw Exception('Unable to call Daxy to record request.');
      }

      return DaxyProxyEntry.fromJson(result);
    } finally {
      _callbacks.remove(request.id);
    }
  }
}
