import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:daxy_server/src/extensions/proxy_interceptor_extension.dart';
import 'package:json_rpc_2/error_code.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:template_expressions/template_expressions.dart';

/// Server-side peer for the connecting GUI.
///
/// The GUI is the operator-facing process. This peer exposes the RPC methods the
/// GUI uses to drive the server: [evaluateExpression] previews a template against
/// a captured request/response, [persist] reads and writes intercepted data, and
/// [testInterceptors] reports why each interceptor does or does not match.
class const DaxyGui({
  /// Source of interceptor definitions and the shared template context.
  required final InterceptorRepository _interceptorRepository,
  required super.peer,
  /// Reads and writes persisted interceptors and variables.
  required final PersistenceRepository _persistenceRepository,
  /// Source of standard and transient variables used when evaluating templates.
  required final VariableRepository _variableRepository,
}) extends DaxyPeer {
  @override
  void initialize() {
    // Preview a template expression the way the interceptors would, returning a
    // [EvaluateExpressionParams] result for the GUI to display.
    RpcMethod.evaluateExpression.listen(peer, (params) async {
      final expression = params.expression;
      final request = params.request;
      final response = params.response;

      // Guard the inputs the expression depends on so the GUI gets a clear
      // placeholder instead of an opaque error.
      if (expression == null) {
        return EvaluateExpressionParams.fromServer(
          result: '<No expression to evaluate>',
        );
      }
      if (request == null) {
        return EvaluateExpressionParams.fromServer(
          result: '<Missing request for expression>',
        );
      }

      // Build the same evaluation context an interceptor condition would use.
      final context = InterceptorContext(
        request: request,
        response: response,
        templateContext: _interceptorRepository.templateContext,
        vars: _variableRepository.variables,
      ).asContext();

      final template = Template(expression);
      try {
        final result = template.evaluate(context: context);

        return EvaluateExpressionParams.fromServer(result: result);
      } catch (e) {
        throw RpcException(SERVER_ERROR, 'Error evaluating expression: $e');
      }
    });

    // Delegate persistence operations straight to the persistence repository.
    RpcMethod.persist.listen(peer, (params) async {
      await _persistenceRepository.persist(params: params);

      return params;
    });

    // Run every interceptor's matches() against the given request/response with
    // `force: true` (so `enabled` is ignored) and report the per-interceptor
    // non-match reason, if any.
    RpcMethod.testInterceptors.listen(peer, (params) async {
      final results = <String, String?>{};

      for (final interceptor in _interceptorRepository.interceptors.values) {
        final (_, reason) = interceptor.matches(
          params.request,
          force: true,
          response: params.response,
          templateContext: _interceptorRepository.templateContext,
          variables: _variableRepository.variables,
        );

        results[interceptor.id] = reason;
      }

      return TestInterceptorResponse(results: results);
    });

    super.initialize();
  }
}
