// Shared model and RPC payload library for the Daxy proxy system.
//
// `daxy_common` is the boundary that every Daxy process speaks: the Daxy GUI
// (Flutter app), the headless Daxy server, and the proxied application (often
// via a `daxy_plugin_http`-style client).  It is split into three groups that
// mirror the proxy request flow:
//
//  * **Model** -- the domain objects a request or response is described with
//    (DaxyProxyEntry), how interceptors are defined (ProxyInterceptor,
//    InterceptorCondition, InterceptorResponder), and the context they are
//    evaluated against (InterceptorContext).  All model types are Jsonable.
//  * **Params** -- the Jsonable payloads carried over the RPC bridge between the
//    processes (attach handshakes, proxy requests, persistence, expression
//    evaluation, transient variables, and interceptor test results).
//  * **RPC** -- the RpcMethod / RpcNotification definitions, plus the enums that
//    describe persistence collections, error codes, and variable kinds.
export 'src/client/daxy_headless_client.dart';
export 'src/model/daxy_proxy_entry.dart';
export 'src/model/interceptor_condition.dart';
export 'src/model/interceptor_context.dart';
export 'src/model/interceptor_responder.dart';
export 'src/model/jsonable.dart';
export 'src/model/proxy_interceptor.dart';
export 'src/model/proxy_on_type.dart';
// -- RPC payloads (params) carried between the Daxy processes.
export 'src/params/attach_params.dart';
export 'src/params/evaluate_expression_params.dart';
export 'src/params/intercept_params.dart';
export 'src/params/intercepted_params.dart';
export 'src/params/persistence_params.dart';
export 'src/params/proxy_params.dart';
export 'src/params/test_interceptor_params.dart';
export 'src/params/transient_variables_params.dart';
// -- RPC bridge definitions and the enums that describe them.
export 'src/rpc/persist_collection.dart';
export 'src/rpc/rpc_error_code.dart';
export 'src/rpc/rpc_functions.dart';
export 'src/rpc/variable_type.dart';
