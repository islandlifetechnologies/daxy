// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'interceptor_condition.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

InterceptorCondition _$InterceptorConditionFromJson(
  Map<String, dynamic> json,
) => InterceptorCondition(
  contextPath: json['contextPath'] as String,
  criteria: json['criteria'] as String,
  id: json['id'] as String?,
);

Map<String, dynamic> _$InterceptorConditionToJson(
  InterceptorCondition instance,
) => <String, dynamic>{
  'contextPath': instance.contextPath,
  'criteria': instance.criteria,
  'id': instance.id,
};
