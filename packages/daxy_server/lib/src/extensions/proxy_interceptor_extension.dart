import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/src/extensions/interceptor_condition_extension.dart';

/// Server-side matching logic for a [ProxyInterceptor].
///
/// Determines whether an interceptor matches a given [request] (and optional
/// [response]) and, when it does not, why.
extension ProxyInterceptorExtension on ProxyInterceptor {
  /// Returns `(match, reason)`.
  ///
  /// `match` is true only when the interceptor is [enabled] (or [force] is set),
  /// the URI and plugin match, the [ProxyOnType] is satisfied, and every
  /// condition matches. `reason` describes the first failing condition; it is
  /// null when the interceptor matches.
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

    // Interceptors only run when enabled unless `force` is used (as in the GUI's
    // testInterceptors).
    if (enabled || force) {
      // For the URI, first try an exact match then try a RegExp.
      if ((uri == request.uri.toString() ||
              RegExp(uri).hasMatch(request.uri.toString())) &&
          RegExp(plugin).hasMatch(request.plugin)) {
        // A request-type interceptor matches on the request alone; a
        // response-type one only when a response is present.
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
