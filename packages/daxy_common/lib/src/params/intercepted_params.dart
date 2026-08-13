import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'intercepted_params.g.dart';

/// Parameters that inform the Daxy GUI that a proxied request has been
/// intercepted.
@JsonSerializable()
class InterceptedParams implements Jsonable {
  InterceptedParams({required this.interceptorId, required this.requestId});

  factory InterceptedParams.fromJson(Map<String, dynamic> json) =>
      _$InterceptedParamsFromJson(json);

  final String interceptorId;
  final String requestId;

  @override
  Map<String, dynamic> toJson() => _$InterceptedParamsToJson(this);
}
