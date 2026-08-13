import 'package:daxy_common/daxy_common.dart';

class InterceptorContext {
  InterceptorContext({
    required this.request,
    required this.response,
    required this.templateContext,
    required this.vars,
  });

  final DaxyProxyEntry request;
  final DaxyProxyEntry? response;
  final Map<String, dynamic> templateContext;
  final Map<String, dynamic> vars;

  Map<String, dynamic> asContext() => {
    ...templateContext,
    'method': request.method,
    'request': request.fullContext,
    'requestBody': request.asJson('body'),
    'response': response?.fullContext,
    'responseBody': response?.asJson('body'),
    'uri': request.uri.toString(),
    'vars': vars,
  };
}
