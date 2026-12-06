// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'proxy_interceptor.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

ProxyInterceptor _$ProxyInterceptorFromJson(Map<String, dynamic> json) =>
    ProxyInterceptor(
      conditions: (json['conditions'] as List<dynamic>)
          .map((e) => InterceptorCondition.fromJson(e as Map<String, dynamic>))
          .toList(),
      description: json['description'] as String?,
      enabled: json['enabled'] as bool? ?? true,
      id: json['id'] as String?,
      interceptorName: json['interceptorName'] as String?,
      on:
          $enumDecodeNullable(_$ProxyOnTypeEnumMap, json['on']) ??
          ProxyOnType.request,
      plugin: json['plugin'] as String,
      responder: InterceptorResponder.fromJson(
        json['responder'] as Map<String, dynamic>,
      ),
      timestamp: json['timestamp'] == null
          ? null
          : DateTime.parse(json['timestamp'] as String),
      uri: json['uri'] as String,
      variables: json['variables'] as Map<String, dynamic>,
    );

Map<String, dynamic> _$ProxyInterceptorToJson(ProxyInterceptor instance) =>
    <String, dynamic>{
      'conditions': instance.conditions.map((e) => e.toJson()).toList(),
      'description': instance.description,
      'enabled': instance.enabled,
      'interceptorName': instance.interceptorName,
      'on': _$ProxyOnTypeEnumMap[instance.on]!,
      'plugin': instance.plugin,
      'responder': instance.responder.toJson(),
      'uri': instance.uri,
      'variables': instance.variables,
      'id': instance.id,
      'timestamp': instance.timestamp.toIso8601String(),
    };

const _$ProxyOnTypeEnumMap = {
  ProxyOnType.request: 'request',
  ProxyOnType.response: 'response',
};
