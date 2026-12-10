import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';

/// A named RPC call that expects a response, with typed decode/encode steps.
///
/// Each static member describes one method on the proxy bridge (attach, proxy,
/// execute, persist, evaluate, test) and how to turn the wire map into the
/// typed [Jsonable] on both the receiving and returning side.
class RpcMethod<X extends Jsonable, Y extends Jsonable>._({
  required super.name,
  required super.onReceived,

  /// Decodes the raw response object back into the typed [Y] on the caller side.
  required final Y Function(Object? obj) onReturn,
}) extends _RpcBase<X> {
  /// Inform the Daxy server that a client is attaching.  When a client of a
  /// particular type attaches, any already attached client of the same time
  /// will be disconnected by the server.  The returned value confirms to the
  /// client that the server accepted the attachment.
  static final attach = RpcMethod._(
    name: 'attach',
    onReceived: (map) => AttachParams.fromJson(Map<String, dynamic>.from(map)),
    onReturn: (obj) => AttachParams.fromJson(obj as Map<String, dynamic>),
  );

  /// Request from the Daxy GUI to the server to evaluate a template expression
  /// and get the result of the evaluation.
  static final evaluateExpression = RpcMethod._(
    name: 'evaluateExpression',
    onReceived: (map) =>
        EvaluateExpressionParams.fromJson(Map<String, dynamic>.from(map)),
    onReturn: (obj) =>
        EvaluateExpressionParams.fromJson(obj as Map<String, dynamic>),
  );

  /// Call back from the server to the application stating that the application
  /// should perform a live execution of the request.  This will return the
  /// value from the live execution.
  static final onExecute = RpcMethod._(
    name: 'onExecute',
    onReceived: (map) => ProxyParams.fromJson(Map<String, dynamic>.from(map)),
    onReturn: (obj) => DaxyProxyEntry.fromJson(obj as Map<String, dynamic>),
  );

  /// Call back from the server to a headless client asking whether it wants to
  /// intercept a request or response.  Returning an [InterceptResponse] with
  /// a `null` interceptor means "not intercepted".
  static final onIntercept = RpcMethod._(
    name: 'onIntercept',
    onReceived: (map) =>
        InterceptParams.fromJson(Map<String, dynamic>.from(map)),
    onReturn: (obj) => InterceptResponse.fromJson(obj as Map<String, dynamic>),
  );

  /// Call from the Daxy GUI client to the server to inform the server to update
  /// the persisted data.
  static final persist = RpcMethod._(
    name: 'persist',
    onReceived: (map) =>
        PersistenceParams.fromJson(Map<String, dynamic>.from(map)),
    onReturn: (obj) => PersistenceParams.fromJson(obj as Map<String, dynamic>),
  );

  /// Call from the application to the server to attempt to proxy a request.
  /// The server will check the request against any persisted interceptors.  If
  /// one matches, that interceptor will be used to process the request.
  /// Otherwise, the server will call back to the application utilizing the
  /// [onExecute] method requesting the application to actually execute the
  /// call.
  static final proxy = RpcMethod._(
    name: 'proxy',
    onReceived: (map) => ProxyParams.fromJson(Map<String, dynamic>.from(map)),
    onReturn: (obj) => DaxyProxyEntry.fromJson(obj as Map<String, dynamic>),
  );

  /// Call from the Daxy GUI to the server to attempt to determine whether
  /// interceptors matched a particular request & response or not, and if not,
  /// try to get the reason they didn't match.
  static final testInterceptors = RpcMethod._(
    name: 'testInterceptors',
    onReceived: (map) =>
        TestInterceptorParams.fromJson(Map<String, dynamic>.from(map)),
    onReturn: (obj) =>
        TestInterceptorResponse.fromJson(obj as Map<String, dynamic>),
  );

  static final _logger = Logger('RpcMethod');

  /// Binds a listener for an incoming RPC method call.  This will convert the
  /// RPC [params] to the proper object, call the [execute] callback, and
  /// serialize the response to return back to the calling client.
  void listen(
    Server peer,
    Future<Y> Function(X params) execute,
  ) => peer.registerMethod(name, (Parameters params) async {
    if (_logger.level.compareTo(Level.FINE) <= 0) {
      _logger.fine(
        'incoming -- $name: ${params.asMap.values.map(_shorten).join(', ')}',
      );
    }
    final p = onReceived(params.asMap);
    final result = await execute(p);
    return result.toJson();
  });

  /// Sends a RPC method call to a server.  This accepts the [params],
  /// serializes them, waits for the server to respond, and deserializes the
  /// returned value to the proper object.
  Future<Y> send(Client peer, X params) async {
    if (_logger.level.compareTo(Level.FINE) <= 0) {
      _logger.fine(
        'sending -- $name: ${params.toJson().values.map(_shorten).join(', ')}',
      );
    }
    return onReturn(await peer.sendRequest(name, params.toJson()));
  }
}

/// A named RPC call that never expects a response (a fire-and-forget
/// notification), with a typed decode step.
class RpcNotification<X extends Jsonable>._({
  required super.name,
  required super.onReceived,
}) extends _RpcBase<X> {
  /// Notifies the Daxy GUI that a proxied request has been intercepted.
  static final intercepted = RpcNotification._(
    name: 'intercepted',
    onReceived: (map) =>
        InterceptedParams.fromJson(Map<String, dynamic>.from(map)),
  );

  /// Notifies the Daxy GUI that persisted data has changed.
  static final onPersistenceChanged = RpcNotification._(
    name: 'onPersistenceChanged',
    onReceived: (map) =>
        PersistenceParams.fromJson(Map<String, dynamic>.from(map)),
  );

  /// Notification to the Daxy GUI that a proxied request has been processed by
  /// the server.
  static final onRequest = RpcNotification._(
    name: 'onRequest',
    onReceived: (map) =>
        DaxyProxyEntry.fromJson(Map<String, dynamic>.from(map)),
  );

  /// Notification to the Daxy GUI that a proxied response has been processed by
  /// the server.
  static final onResponse = RpcNotification._(
    name: 'onResponse',
    onReceived: (map) =>
        DaxyProxyEntry.fromJson(Map<String, dynamic>.from(map)),
  );

  /// Notifies the Daxy GUI that an interceptor has created or modified transient
  /// variables.
  static final onTransientVariablesChanged = RpcNotification._(
    name: 'onTransientVariablesChanged',
    onReceived: (map) =>
        TransientVariablesParams.fromJson(Map<String, dynamic>.from(map)),
  );

  static final _logger = Logger('RpcNotification');

  /// Binds a listener for an incoming RPC notification call.  This will convert
  /// the RPC [params] to the proper object and then call the [execute]
  /// callback.
  void listen(
    Server peer,
    void Function(X params) execute,
  ) => peer.registerMethod(name, (Parameters params) {
    if (_logger.level.compareTo(Level.FINE) <= 0) {
      _logger.fine(
        'incoming -- $name: ${params.asMap.values.map(_shorten).join(', ')}',
      );
    }
    final p = onReceived(params.asMap);
    execute(p);
  });

  /// Sends a RPC notification call to a server.  This accepts the [params],
  /// serializes them, sends the notification to the server without waiting for
  /// a response.
  void send(Client peer, X params) {
    if (_logger.level.compareTo(Level.FINE) <= 0) {
      _logger.fine(
        'sending -- $name: ${params.toJson().values.map(_shorten).join(', ')}',
      );
    }
    peer.sendNotification(name, params.toJson());
  }
}

/// Shared construction data for a [RpcMethod] or [RpcNotification]: the wire
/// name and how to decode an incoming params map into the typed object.
class _RpcBase<X extends Jsonable>({
  /// The name used to register/lookup the method or notification on the bridge.
  required final String name,

  /// Decodes the raw incoming params map into the typed [X].
  required final X Function(Map<dynamic, dynamic> map) onReceived,
});

/// Truncates a value's string form for single-line log output: newlines become
/// spaces and anything past 17 characters is elided with an ellipsis.
String _shorten(dynamic input) {
  var result = input.toString().replaceAll('\n', ' ');
  if (result.length > 17) {
    result = '${result.substring(0, 17)}...';
  }

  return result;
}
