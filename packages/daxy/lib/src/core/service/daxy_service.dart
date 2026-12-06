import 'dart:async';

import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy/src/core/repository/repository_locator.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Maintains the GUI's connection to the Daxy server over a WebSocket.
///
/// [DaxyService] is a [StreamNotifier] that the widget tree observes: it emits a
/// notification whenever the connection state or the repositories change.  It
/// owns a reconnect loop (see [initialize]) that (re)establishes the RPC
/// [Peer], routes incoming server notifications to the repositories, and
/// registers the GUI as a client.  It also exposes the outgoing RPC calls used
/// to persist interceptors/variables and to evaluate/test against them.
class DaxyService({
  /// The dependency-injection hub used to reach the GUI-side repositories.
  required final RepositoryLocator locator,

  /// The WebSocket endpoint of the Daxy server.
  required final Uri uri,
}) extends StreamNotifier<void> {
  final _logger = Logger('DaxyService');

  var _connected = false;
  var _disposed = false;
  Peer? _peer;

  /// Whether a live RPC connection to the server is currently established.
  bool get isConnected => _connected;

  /// Tells the server to delete all persisted interceptors.  A no-op when the
  /// GUI is not connected.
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

  /// Tells the server to delete all persisted variables.  A no-op when the GUI
  /// is not connected.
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

  /// Tells the server to delete the interceptor with [id].  A no-op when the
  /// GUI is not connected.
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

  /// Tells the server to delete the variable with [key].  A no-op when the GUI
  /// is not connected.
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

  @override
  void dispose() {
    // Stop the reconnect loop, mark ourselves disposed, and tear down any
    // active connection.
    _connected = false;
    _disposed = true;
    _peer?.close();
    _peer = null;
    super.dispose();
  }

  /// Asks the server to evaluate a `${...}` template [expression] against the
  /// [container]'s request/response context.
  ///
  /// Returns a human-readable placeholder instead of a real result when the GUI
  /// is not connected (`'<not connected to server>'`) or when the evaluation
  /// yields no value (`'<null>'`).
  Future<dynamic> evaluateExpression({
    required DaxyProxyEntryContainer container,
    required String expression,
  }) async {
    final peer = _peer;
    EvaluateExpressionParams? response;
    if (peer == null) {
      // Not connected: surface a placeholder so the UI can show something
      // meaningful without a server round-trip.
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

    // A null result is likewise surfaced as a placeholder.
    return response.result ?? '<null>';
  }

  /// The GUI's connection lifecycle.
  ///
  /// Runs forever until [dispose] sets [_disposed].  On each iteration it closes
  /// any stale peer, opens a fresh WebSocket + [Peer], binds handlers for every
  /// incoming notification, registers the GUI as a client via `attach`, and then
  /// awaits the peer stream.  When the server disconnects the await completes
  /// (or an error is caught) and the loop retries after a short delay, giving
  /// the GUI automatic reconnection.
  Future<void> initialize() async {
    while (!_disposed) {
      _connected = false;
      // Close any connection from a previous iteration before reconnecting.
      // ignore: unawaited_futures
      _peer?.close();
      _peer = null;
      notifyListeners(null);

      try {
        final socket = WebSocketChannel.connect(uri);
        final peer = Peer(socket.cast<String>());

        // Route the "intercepted" notification to the container repository so
        // the matching request is flagged as intercepted.
        RpcNotification.intercepted.listen(peer, (params) async {
          final repo = locator.containerRepository;

          repo.intercepted(
            interceptorId: params.interceptorId,
            requestId: params.requestId,
          );
        });

        // When persisted data changes on the server, refresh the relevant
        // repository.  Standard variables are nested under a 'variables' key.
        RpcNotification.onPersistenceChanged.listen(peer, (params) async {
          switch (params.collection) {
            case PersistCollection.ignore:
              final raw = params.value['ignores'];
              final patterns = raw is Map
                  ? List<String>.from(raw['patterns'] ?? const [])
                  : const <String>[];
              locator.ignoreRepository.reload(patterns);
              final removedIds = locator.containerRepository.removeIgnored();
              if (removedIds.contains(
                locator.sessionRepository.selectedRequestId,
              )) {
                locator.sessionRepository.selectedRequestId = null;
              }
              break;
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

        // Transient variables are pushed on their own notification.
        RpcNotification.onTransientVariablesChanged.listen(
          peer,
          (params) => locator.variableRepository.setAll(
            VariableType.transient,
            params.variables,
          ),
        );

        // New proxied requests populate the request list.
        RpcNotification.onRequest.listen(peer, (params) async {
          final repo = locator.containerRepository;

          repo.attachRequest(params);
        });

        // New proxied responses attach to their matching request container.
        RpcNotification.onResponse.listen(peer, (params) async {
          final repo = locator.containerRepository;

          repo.attachResponse(params);
        });

        // Start receiving; the returned future completes when the peer closes,
        // which is what drives the reconnect loop above.
        final future = peer.listen();

        // Register the GUI as a client.  The server acknowledges the attach,
        // after which we consider the connection live.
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

      // Back off briefly before retrying, unless we have been disposed.
      if (!_disposed) {
        await Future.delayed(const Duration(seconds: 1));
      }
    }
  }

  /// Asks the server to run the interceptors against [container]'s
  /// request/response and reports which (if any) matched.  Returns `null` when
  /// the GUI is not connected.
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

  /// Tells the server to persist (write) the given ignore [patterns].  A no-op
  /// when the GUI is not connected.
  Future<void> updateIgnores(List<String> patterns) async {
    final peer = _peer;
    if (peer != null) {
      await RpcMethod.persist.send(
        peer,
        PersistenceParams(
          collection: PersistCollection.ignore,
          key: 'ignores',
          mode: PersistMode.write,
          value: {'patterns': patterns},
        ),
      );
    }
  }

  /// Tells the server to persist (write) the given [interceptor].  A no-op when
  /// the GUI is not connected.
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

  /// Tells the server to persist (write) the given [variables].  A no-op when
  /// the GUI is not connected.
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
