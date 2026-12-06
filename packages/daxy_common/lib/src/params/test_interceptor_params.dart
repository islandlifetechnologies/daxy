import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'test_interceptor_params.g.dart';

/// Parameters sent from the Daxy GUI to the server to ask whether each
/// interceptor matches a given request/response.
@JsonSerializable(explicitToJson: true)
class const TestInterceptorParams({
  /// The request to test interceptors against.
  required final DaxyProxyEntry request,

  /// The response to test interceptors against, if one is available.
  required final DaxyProxyEntry? response,
}) implements Jsonable {
  factory TestInterceptorParams.fromJson(Map<String, dynamic> json) =>
      _$TestInterceptorParamsFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$TestInterceptorParamsToJson(this);
}

/// The server's reply to a [TestInterceptorParams] request: for each
/// interceptor, why it did not match.
@JsonSerializable(explicitToJson: true)
class const TestInterceptorResponse({
  /// The mapping of interceptor ids to the reason why it doesn't match.  If the
  /// reason is empty, the interceptor is a match for corresponding request.
  required final Map<String, String?> results,
}) implements Jsonable {
  factory TestInterceptorResponse.fromJson(Map<String, dynamic> json) =>
      _$TestInterceptorResponseFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$TestInterceptorResponseToJson(this);
}
