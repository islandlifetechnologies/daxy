import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/src/extensions/interceptor_condition_extension.dart';

extension ProxyInterceptorExtension on ProxyInterceptor {
  (bool, String?) matches(
    DaxyProxyEntry request, {
    bool force = false,
    DaxyProxyEntry? response,
    Map<String, dynamic> templateContext = const {},
    Map<String, dynamic> variables = const {},
  }) {
    final cRes = response;
    var result = false;
    String? reason;

    final context = InterceptorContext(
      request: request,
      response: response,
      templateContext: templateContext,
      vars: variables,
    );

    if (enabled || force) {
      // For the URI, first try an exact match then try a RegExp.
      if ((uri == request.uri.toString() ||
              RegExp(uri).hasMatch(request.uri.toString())) &&
          RegExp(plugin).hasMatch(request.plugin)) {
        if (on == ProxyOnType.request ||
            (on == ProxyOnType.response && cRes != null)) {
          result = true;

          for (final condition in conditions) {
            result = condition.matches(context);

            if (!result) {
              reason = '[${condition.contextPath}] != [${condition.criteria}]';
              break;
            }
          }

          if (cRes != null) {
            for (final condition in conditions) {
              result = condition.matches(context);
              if (!result) {
                reason =
                    '[${condition.contextPath}] != [${condition.criteria}]';
                break;
              }
            }
          }
        }
      } else {
        reason = 'URI does not match';
      }
    }

    return (result, reason);
  }
}
