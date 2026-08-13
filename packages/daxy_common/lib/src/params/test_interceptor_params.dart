import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'test_interceptor_params.g.dart';

/// Parameters sent between the application and the server to handshake proxied
/// requests.
@JsonSerializable(explicitToJson: true)
class TestInterceptorParams implements Jsonable {
  TestInterceptorParams({required this.request, required this.response});

  factory TestInterceptorParams.fromJson(Map<String, dynamic> json) =>
      _$TestInterceptorParamsFromJson(json);

  final DaxyProxyEntry request;
  final DaxyProxyEntry? response;

  @override
  Map<String, dynamic> toJson() => _$TestInterceptorParamsToJson(this);
}

@JsonSerializable(explicitToJson: true)
class TestInterceptorResponse implements Jsonable {
  TestInterceptorResponse({required this.results});

  factory TestInterceptorResponse.fromJson(Map<String, dynamic> json) =>
      _$TestInterceptorResponseFromJson(json);

  /// The mapping of interceptor ids to the reason why it doesn't match.  If the
  /// reason is empty, the interceptor is a match for corresponding request.
  final Map<String, String?> results;

  @override
  Map<String, dynamic> toJson() => _$TestInterceptorResponseToJson(this);
}
