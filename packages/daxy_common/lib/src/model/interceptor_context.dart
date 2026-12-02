import 'package:daxy_common/daxy_common.dart';

/// Bundles everything an interceptor needs to evaluate its conditions and to
/// build a response: the incoming [request], the (optional) [response] already
/// produced by the application, the raw [templateContext], and the [vars]
/// (transient variables) currently in effect.
///
/// [asContext] flattens these into the map that the `template_expressions`
/// `Template` evaluates `${...}` expressions against.
class const InterceptorContext({
  /// The request this interception is being evaluated for.
  required final DaxyProxyEntry request,

  /// The response already produced for the request, if one exists; `null` while
  /// evaluating on the request side.
  required final DaxyProxyEntry? response,

  /// The raw, undecoded template context supplied by the application.
  required final Map<String, dynamic> templateContext,

  /// The transient variables created by interceptors, keyed by name.
  required final Map<String, dynamic> vars,
}) {
  /// Builds the flat map consumed by a template evaluation, overlaying the
  /// [request] and [response] bodies on top of the raw [templateContext] so the
  /// standard `request`/`response`/`requestBody`/`responseBody` keys are
  /// available to conditions and responders.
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
