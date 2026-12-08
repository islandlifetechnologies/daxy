import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'intercept_params.g.dart';

/// Parameters sent from the server to a headless client to ask whether it
/// wants to intercept a request (or response).
@JsonSerializable(explicitToJson: true)
class const InterceptParams({
  /// The request being evaluated.
  required final DaxyProxyEntry request,

  /// The response being evaluated, or `null` during the request phase.
  final DaxyProxyEntry? response,
}) implements Jsonable {
  factory InterceptParams.fromJson(Map<String, dynamic> json) =>
      _$InterceptParamsFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$InterceptParamsToJson(this);
}

/// Response returned by a headless client to an `onIntercept` query.
///
/// When [interceptor] is `null`, the request/response is not intercepted by
/// this headless client. When non-null, the server applies [interceptor]
/// without persisting it.
@JsonSerializable(explicitToJson: true)
class const InterceptResponse({
  /// The interceptor to apply, or `null` when not intercepted.
  final ProxyInterceptor? interceptor,
}) implements Jsonable {
  /// Convenience constructor representing a "not intercepted" response.
  const InterceptResponse.notIntercepted() : this(interceptor: null);

  factory InterceptResponse.fromJson(Map<String, dynamic> json) =>
      _$InterceptResponseFromJson(json);

  /// Whether the headless client chose to intercept the request/response.
  bool get isIntercepted => interceptor != null;

  @override
  Map<String, dynamic> toJson() => _$InterceptResponseToJson(this);
}
