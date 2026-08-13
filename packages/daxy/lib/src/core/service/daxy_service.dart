import 'dart:async';

import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class DaxyService extends StreamNotifier<void> {
  DaxyService({required this.locator, required this.uri});

  final _logger = Logger('DaxyService');

  final RepositoryLocator locator;
  final Uri uri;

  var _connected = false;
  var _disposed = false;
  Peer? _peer;

  bool get isConnected => _connected;

  @override
  void dispose() {
    _connected = false;
    _disposed = true;
    _peer?.close();
    _peer = null;
    super.dispose();
  }

  Future<void> initialize() async {
    while (!_disposed) {
      _connected = false;
      // ignore: unawaited_futures
      _peer?.close();
      _peer = null;
      notifyListeners(null);

      try {
        final socket = WebSocketChannel.connect(uri);
        final peer = Peer(socket.cast<String>());

        RpcNotification.intercepted.listen(peer, (params) async {
          final repo = locator.containerRepository;

          repo.intercepted(
            interceptorId: params.interceptorId,
            requestId: params.requestId,
          );
        });

        RpcNotification.onPersistenceChanged.listen(peer, (params) async {
          switch (params.collection) {
            case PersistCollection.interceptor:
              locator.interceptorRepository.reload(
                Map<String, dynamic>.from(params.value),
              );
              break;
            case PersistCollection.variable:
              locator.variableRepository.setAll(
                VariableType.standard,
                Map<String, String>.from(params.value['variables'] ?? {}),
              );
              break;
          }
        });

        RpcNotification.onTransientVariablesChanged.listen(
          peer,
          (params) => locator.variableRepository.setAll(
            VariableType.transient,
            params.variables,
          ),
        );

        RpcNotification.onRequest.listen(peer, (params) async {
          final repo = locator.containerRepository;

          repo.attachRequest(params);
        });

        RpcNotification.onResponse.listen(peer, (params) async {
          final repo = locator.containerRepository;

          repo.attachResponse(params);
        });

        final future = peer.listen();

        await RpcMethod.attach.send(
          peer,
          AttachParams(name: 'Daxy', type: AttachType.gui),
        );

        _connected = true;
        _peer = peer;
        notifyListeners(null);

        await future;
      } catch (e, stack) {
        _logger.severe('Error connecting to server.', e, stack);
      }

      if (!_disposed) {
        await Future.delayed(const Duration(seconds: 1));
      }
    }
  }

  Future<void> clearInterceptors() async {
    final peer = _peer;

    if (peer != null) {
      await RpcMethod.persist.send(
        peer,
        PersistenceParams(
          collection: PersistCollection.interceptor,
          mode: PersistMode.deleteAll,
        ),
      );
    }
  }

  Future<void> clearVariables() async {
    final peer = _peer;

    if (peer != null) {
      await RpcMethod.persist.send(
        peer,
        PersistenceParams(
          collection: PersistCollection.variable,
          mode: PersistMode.deleteAll,
        ),
      );
    }
  }

  Future<void> deleteInterceptor(String id) async {
    final peer = _peer;
    if (peer != null) {
      await RpcMethod.persist.send(
        peer,
        PersistenceParams(
          collection: PersistCollection.interceptor,
          key: id,
          mode: PersistMode.delete,
        ),
      );
    }
  }

  Future<void> deleteVariable(String key) async {
    final peer = _peer;
    if (peer != null) {
      await RpcMethod.persist.send(
        peer,
        PersistenceParams(
          collection: PersistCollection.variable,
          key: key,
          mode: PersistMode.delete,
        ),
      );
    }
  }

  Future<dynamic> evaluateExpression({
    required DaxyProxyEntryContainer container,
    required String expression,
  }) async {
    final peer = _peer;
    EvaluateExpressionParams? response;
    if (peer == null) {
      return '<not connected to server>';
    } else {
      response = await RpcMethod.evaluateExpression.send(
        peer,
        EvaluateExpressionParams.fromGui(
          expression: expression,
          request: container.request,
          response: container.response,
        ),
      );
    }

    return response.result ?? '<null>';
  }

  Future<TestInterceptorResponse?> testInterceptors({
    required DaxyProxyEntryContainer container,
  }) async {
    final peer = _peer;
    TestInterceptorResponse? response;
    if (peer != null) {
      response = await RpcMethod.testInterceptors.send(
        peer,
        TestInterceptorParams(
          request: container.request,
          response: container.response,
        ),
      );
    }

    return response;
  }

  Future<void> updateInterceptor(ProxyInterceptor interceptor) async {
    final peer = _peer;
    if (peer != null) {
      await RpcMethod.persist.send(
        peer,
        PersistenceParams(
          collection: PersistCollection.interceptor,
          key: interceptor.id,
          mode: PersistMode.write,
          value: interceptor.toJson(),
        ),
      );
    }
  }

  Future<void> updateVariables(Map<String, dynamic> variables) async {
    final peer = _peer;
    if (peer != null) {
      await RpcMethod.persist.send(
        peer,
        PersistenceParams(
          collection: PersistCollection.variable,
          key: 'variables',
          mode: PersistMode.write,
          value: variables,
        ),
      );
    }
  }
}
