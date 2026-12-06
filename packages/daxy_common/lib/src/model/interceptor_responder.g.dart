// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'interceptor_responder.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

InterceptorResponder _$InterceptorResponderFromJson(
  Map<String, dynamic> json,
) => InterceptorResponder(
  context: json['context'] as Map<String, dynamic>,
  delay: json['delay'] == null
      ? Duration.zero
      : Duration(microseconds: (json['delay'] as num).toInt()),
  id: json['id'] as String?,
  respondTo: $enumDecode(_$ProxyOnTypeEnumMap, json['respondTo']),
);

Map<String, dynamic> _$InterceptorResponderToJson(
  InterceptorResponder instance,
) => <String, dynamic>{
  'context': instance.context,
  'delay': instance.delay.inMicroseconds,
  'respondTo': _$ProxyOnTypeEnumMap[instance.respondTo]!,
  'id': instance.id,
};

const _$ProxyOnTypeEnumMap = {
  ProxyOnType.request: 'request',
  ProxyOnType.response: 'response',
};
