// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'intercept_params.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

InterceptParams _$InterceptParamsFromJson(Map<String, dynamic> json) =>
    InterceptParams(
      request: DaxyProxyEntry.fromJson(json['request'] as Map<String, dynamic>),
      response: json['response'] == null
          ? null
          : DaxyProxyEntry.fromJson(json['response'] as Map<String, dynamic>),
    );

Map<String, dynamic> _$InterceptParamsToJson(InterceptParams instance) =>
    <String, dynamic>{
      'request': instance.request.toJson(),
      'response': instance.response?.toJson(),
    };

InterceptResponse _$InterceptResponseFromJson(Map<String, dynamic> json) =>
    InterceptResponse(
      interceptor: json['interceptor'] == null
          ? null
          : ProxyInterceptor.fromJson(
              json['interceptor'] as Map<String, dynamic>,
            ),
    );

Map<String, dynamic> _$InterceptResponseToJson(InterceptResponse instance) =>
    <String, dynamic>{'interceptor': instance.interceptor?.toJson()};
