// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'evaluate_expression_params.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

EvaluateExpressionParams _$EvaluateExpressionParamsFromJson(
  Map<String, dynamic> json,
) => EvaluateExpressionParams(
  expression: json['expression'] as String?,
  request: json['request'] == null
      ? null
      : DaxyProxyEntry.fromJson(json['request'] as Map<String, dynamic>),
  response: json['response'] == null
      ? null
      : DaxyProxyEntry.fromJson(json['response'] as Map<String, dynamic>),
  result: json['result'],
);

Map<String, dynamic> _$EvaluateExpressionParamsToJson(
  EvaluateExpressionParams instance,
) => <String, dynamic>{
  'expression': instance.expression,
  'request': instance.request?.toJson(),
  'response': instance.response?.toJson(),
  'result': instance.result,
};
