import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/src/extensions/proxy_interceptor_extension.dart';
import 'package:logging/logging.dart';

/// Reserved for interceptors that prompt the operator before proceeding.
typedef PromptCallback = Future<DaxyProxyEntry?> Function(
  ProxyOnType on,
  DaxyProxyEntry? entry,
);

/// Factory that builds a fresh [InterceptorRepository].
typedef InterceptorFactory = InterceptorRepository Function();

/// Holds the active [ProxyInterceptor]s by id and applies the first matching one
/// to a request or response.
///
/// Interceptors are kept in a map for lookup but applied in the order returned by
/// [ProxyInterceptor.compareTo]. The shared [_templateContext] is exposed
/// read-only so template expressions can see the same values the server uses.
class InterceptorRepository({
  Logger? logger,
  required final Map<String, dynamic> _templateContext,
}) {
  this : _logger = logger ?? Logger('InterceptorRepository');

  /// The active interceptors keyed by id.
  final Map<String, ProxyInterceptor> interceptors = {};
  final Logger _logger;

  var _interceptorsEnabled = true;

  /// Whether interceptors run at all. When false, no interceptor matches.
  bool get enabled => _interceptorsEnabled;

  /// A read-only view of the template context shared with the GUI.
  Map<String, dynamic> get templateContext =>
      Map.unmodifiable(_templateContext);

  /// Applies the first matching interceptor to a request.
  ///
  /// Returns the rewritten request, an optional short-circuit response (if the
  /// interceptor produced one), and the matched interceptor (if any).
  Future<(DaxyProxyEntry?, DaxyProxyEntry?, ProxyInterceptor?)>
  applyRequestInterceptor({
    required DaxyProxyEntry request,
    required Map<String, dynamic> variables,
  }) async {
    DaxyProxyEntry? rreq, rres;
    ProxyInterceptor? inter;
    for (final interceptor in _sortedInterceptors()) {
      final (matches, _) = interceptor.matches(
        request,
        templateContext: _templateContext,
        variables: variables,
      );
      if (matches) {
        _logger.fine('Request Interceptor matched: ${interceptor.display}');
        inter = interceptor;
        (rreq, rres) = await _applyResponder(
          interceptor: interceptor,
          request: request,
          response: null,
          variables: variables,
        );
        break;
      }
    }

    return (rreq, rres, inter);
  }

  /// Applies the first matching interceptor to a response.
  ///
  /// Returns the rewritten request, the (possibly rewritten) response, and the
  /// matched interceptor. Unlike the request variant, the response is never null.
  Future<(DaxyProxyEntry?, DaxyProxyEntry?, ProxyInterceptor?)>
  applyResponseInterceptor({
    required DaxyProxyEntry request,
    required DaxyProxyEntry response,
    required Map<String, dynamic> variables,
  }) async {
    DaxyProxyEntry? rreq, rres;
    ProxyInterceptor? inter;
    for (final interceptor in _sortedInterceptors()) {
      final (matches, _) = interceptor.matches(
        request,
        response: response,
        templateContext: _templateContext,
        variables: variables,
      );
      if (matches) {
        _logger.fine('Response Interceptor matched: ${interceptor.display}');
        inter = interceptor;
        (rreq, rres) = await _applyResponder(
          interceptor: interceptor,
          request: request,
          response: response,
          variables: variables,
        );

        break;
      }
    }

    // Fall back to the original response when the matched interceptor (if any)
    // did not rewrite it.
    return (rreq, rres ?? response, inter);
  }

  /// Releases the interceptor map.
  void dispose() {
    interceptors.clear();
  }

  Future<void> initialize() async {}

  /// Rebuilds the interceptor map from a set of persisted [records], replacing
  /// any currently loaded interceptors.
  void reload(Map<String, dynamic> records) {
    interceptors.clear();
    for (final entry in records.entries) {
      interceptors[entry.key] = ProxyInterceptor.fromJson(entry.value);
    }
  }

  /// Toggles whether interceptors run.
  void setInterceptorsEnabled(bool enabled) {
    _interceptorsEnabled = enabled;
  }

  /// Applies a matched [interceptor]'s [InterceptorResponder] to the entry.
  ///
  /// The responder's context is applied to the request or response depending on
  /// its [InterceptorResponder.respondTo], and any configured delay is honored.
  Future<(DaxyProxyEntry?, DaxyProxyEntry?)> _applyResponder({
    required ProxyInterceptor interceptor,
    required DaxyProxyEntry request,
    DaxyProxyEntry? response,
    required Map<String, dynamic> variables,
  }) async {
    DaxyProxyEntry? rreq, rres;

    final responder = interceptor.responder;

    switch (responder.respondTo) {
      case ProxyOnType.request:
        rreq = request.copyWith(context: responder.context);
        break;
      case ProxyOnType.response:
        // When short-circuiting without a real response, synthesize one from the
        // request.
        rres = (response ?? DaxyProxyEntry.fromRequest(request)).copyWith(
          context: responder.context,
        );
        break;
    }

    // Honor an optional delay configured on the responder.
    if (responder.delay.inMilliseconds > 0) {
      await Future.delayed(responder.delay);
    }

    return (rreq, rres);
  }

  /// The interceptors in application order, via [ProxyInterceptor.compareTo].
  List<ProxyInterceptor> _sortedInterceptors() =>
      interceptors.values.toList()..sort();
}
