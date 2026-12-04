import 'dart:convert';

import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'evaluate_expression_params.g.dart';

/// Parameters sent between the Daxy GUI and server to evaluate expressions.
/// The server has the full context for the expressions, so the GUI requests an
/// evaluation and the server will respond the result.
///
/// The result of an expression may not be encodable.  When that's the case,
/// this will alter the response into an error object to attempt to describe the
/// result as well as why it cannot be encoded.
@JsonSerializable(explicitToJson: true)
class const EvaluateExpressionParams({
  /// The expression to evaluate.
  final String? expression,

  /// The request from the GUI.
  final DaxyProxyEntry? request,

  /// The response from the GUI.
  final DaxyProxyEntry? response,

  /// The result from the server's evaluation of the [request].
  final dynamic result,
}) implements Jsonable {
  /// Convenience function to create a request from the Daxy GUI to send to the
  /// server.
  factory EvaluateExpressionParams.fromGui({
    required String expression,
    required DaxyProxyEntry request,
    required DaxyProxyEntry? response,
  }) => EvaluateExpressionParams(
    expression: expression,
    request: request,
    response: response,
  );

  /// Convenience function to create a response from the server to send to the
  /// Daxy GUI.
  factory EvaluateExpressionParams.fromServer({required dynamic result}) =>
      EvaluateExpressionParams(result: result);

  factory EvaluateExpressionParams.fromJson(Map<String, dynamic> json) =>
      _$EvaluateExpressionParamsFromJson(json);

  @override
  Map<String, dynamic> toJson() {
    try {
      /// Ensure the value can serialized.  If it cannot, this will throw an
      /// exception before it hits the RPC side and causes bigger issues.
      JsonEncoder().convert(result);

      return _$EvaluateExpressionParamsToJson(this);
    } catch (e) {
      // The result isn't JSON-encodable, so describe the failure as an error-
      // shaped map instead of throwing on the wire.
      return {
        'result': {'exception': e.toString(), 'value': response?.toString()},
      };
    }
  }
}
