import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';

/// Methods that get called via the RPC bridge.  Methods expect a response.
class RpcMethod<X extends Jsonable, Y extends Jsonable> extends _RpcBase<X> {
  RpcMethod._({
    required super.name,
    required super.onReceived,
    required this.onReturn,
  });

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

  final Y Function(Object? obj) onReturn;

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

/// Notifications that get called via the RPC bridge.  Notifications do not ever
/// receive a response.
class RpcNotification<X extends Jsonable> extends _RpcBase<X> {
  RpcNotification._({required super.name, required super.onReceived});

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

class _RpcBase<X extends Jsonable> {
  _RpcBase({required this.name, required this.onReceived});

  final String name;
  final X Function(Map<dynamic, dynamic> map) onReceived;
}

String _shorten(dynamic input) {
  var result = input.toString().replaceAll('\n', ' ');
  if (result.length > 17) {
    result = '${result.substring(0, 17)}...';
  }

  return result;
}
