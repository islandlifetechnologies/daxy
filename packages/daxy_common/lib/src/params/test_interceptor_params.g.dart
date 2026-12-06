// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'test_interceptor_params.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

TestInterceptorParams _$TestInterceptorParamsFromJson(
  Map<String, dynamic> json,
) => TestInterceptorParams(
  request: DaxyProxyEntry.fromJson(json['request'] as Map<String, dynamic>),
  response: json['response'] == null
      ? null
      : DaxyProxyEntry.fromJson(json['response'] as Map<String, dynamic>),
);

Map<String, dynamic> _$TestInterceptorParamsToJson(
  TestInterceptorParams instance,
) => <String, dynamic>{
  'request': instance.request.toJson(),
  'response': instance.response?.toJson(),
};

TestInterceptorResponse _$TestInterceptorResponseFromJson(
  Map<String, dynamic> json,
) => TestInterceptorResponse(
  results: Map<String, String?>.from(json['results'] as Map),
);

Map<String, dynamic> _$TestInterceptorResponseToJson(
  TestInterceptorResponse instance,
) => <String, dynamic>{'results': instance.results};
