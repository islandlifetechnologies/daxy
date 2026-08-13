import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/src/extensions/proxy_interceptor_extension.dart';
import 'package:logging/logging.dart';

typedef PromptCallback =
    Future<DaxyProxyEntry?> Function(ProxyOnType on, DaxyProxyEntry? entry);

typedef InterceptorFactory = InterceptorRepository Function();

class InterceptorRepository {
  InterceptorRepository({Logger? logger, required this._templateContext})
    : _logger = logger ?? Logger('InterceptorRepository');

  final Map<String, ProxyInterceptor> interceptors = {};
  final Logger _logger;
  final Map<String, dynamic> _templateContext;

  var _interceptorsEnabled = true;

  bool get enabled => _interceptorsEnabled;

  Map<String, dynamic> get templateContext =>
      Map.unmodifiable(_templateContext);

  void dispose() {
    interceptors.clear();
  }

  Future<void> initialize() async {}

  Future<(DaxyProxyEntry?, DaxyProxyEntry?, ProxyInterceptor?)>
  applyRequestInterceptor({
    required DaxyProxyEntry request,
    required Map<String, dynamic> variables,
  }) async {
    DaxyProxyEntry? rreq, rres;
    ProxyInterceptor? inter;
    for (final interceptor in _sortedInterceptors()) {
      final (matches, _) = interceptor.matches(request);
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

  Future<(DaxyProxyEntry?, DaxyProxyEntry?, ProxyInterceptor?)>
  applyResponseInterceptor({
    required DaxyProxyEntry request,
    required DaxyProxyEntry response,
    required Map<String, dynamic> variables,
  }) async {
    DaxyProxyEntry? rreq, rres;
    ProxyInterceptor? inter;
    for (final interceptor in _sortedInterceptors()) {
      final (matches, _) = interceptor.matches(request, response: response);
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

    return (rreq, rres ?? response, inter);
  }

  void reload(Map<String, dynamic> records) {
    interceptors.clear();
    for (final entry in records.entries) {
      interceptors[entry.key] = ProxyInterceptor.fromJson(entry.value);
    }
  }

  void setInterceptorsEnabled(bool enabled) {
    _interceptorsEnabled = enabled;
  }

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
        rres = (response ?? DaxyProxyEntry.fromRequest(request)).copyWith(
          context: responder.context,
        );
        break;
    }

    if (responder.delay.inMilliseconds > 0) {
      await Future.delayed(responder.delay);
    }

    return (rreq, rres);
  }

  List<ProxyInterceptor> _sortedInterceptors() =>
      interceptors.values.toList()..sort();
}
