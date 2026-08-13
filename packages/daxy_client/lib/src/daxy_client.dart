import 'dart:async';

import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class DaxyClient {
  DaxyClient({
    this.application = '<unknown>',
    Logger? logger,
    this.reconnectTime = const Duration(seconds: 1),
    Uri? uri,
  }) : _logger = logger ?? Logger('DaxyClient'),
       uri = uri ?? Uri.parse('ws://localhost:5433');

  final String application;
  final Duration reconnectTime;
  final Uri uri;

  final Map<String, Future<DaxyProxyEntry> Function()> _callbacks = {};
  final Logger _logger;

  Peer? _peer;
  var _wantConnection = false;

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

        RpcMethod.onExecute.listen(peer, (ProxyParams params) async {
          final uuid = params.request.id;
          final callback = _callbacks[uuid];

          if (callback == null) {
            throw RpcException(
              RpcErrorCode.noExecuteForIndex.index,
              'No execute callback registered for index: $uuid',
            );
          }

          _callbacks.remove(uuid);
          final result = await callback();

          return result;
        });

        final future = peer.listen();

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

  Future<void> disconnect() async {
    _wantConnection = false;
    _callbacks.clear();
    await _peer?.close();
    _peer = null;
  }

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
