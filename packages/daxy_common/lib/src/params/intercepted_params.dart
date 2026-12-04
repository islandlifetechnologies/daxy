import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'intercepted_params.g.dart';

/// Parameters that inform the Daxy GUI that a proxied request has been
/// intercepted.
@JsonSerializable()
class const InterceptedParams({
  /// The id of the [ProxyInterceptor] that matched.
  required final String interceptorId,

  /// The id of the [DaxyProxyEntry] that was intercepted.
  required final String requestId,
}) implements Jsonable {
  factory InterceptedParams.fromJson(Map<String, dynamic> json) =>
      _$InterceptedParamsFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$InterceptedParamsToJson(this);
}
