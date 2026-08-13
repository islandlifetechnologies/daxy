import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:daxy_server/src/extensions/proxy_interceptor_extension.dart';
import 'package:json_rpc_2/error_code.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:template_expressions/template_expressions.dart';

class DaxyGui extends DaxyPeer {
  const DaxyGui({
    required this._interceptorRepository,
    required super.peer,
    required this._persistenceRepository,
    required this._variableRepository,
  });

  final InterceptorRepository _interceptorRepository;
  final PersistenceRepository _persistenceRepository;
  final VariableRepository _variableRepository;

  @override
  void initialize() {
    RpcMethod.evaluateExpression.listen(peer, (params) async {
      final expression = params.expression;
      final request = params.request;
      final response = params.response;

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

    RpcMethod.persist.listen(peer, (params) async {
      await _persistenceRepository.persist(params: params);

      return params;
    });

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
