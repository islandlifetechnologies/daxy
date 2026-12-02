import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'transient_variables_params.g.dart';

/// Sent by the server to the Daxy GUI to inform it that an interceptor has
/// modified transient variables.
@JsonSerializable()
class const TransientVariablesParams({
  /// The key value pairs of the names of the transient variables to their
  /// value.  This will always be a complete list and should replace whatever
  /// list is currently in memory.
  required final Map<String, dynamic> variables,
}) implements Jsonable {
  factory TransientVariablesParams.fromJson(Map<String, dynamic> json) =>
      _$TransientVariablesParamsFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$TransientVariablesParamsToJson(this);
}
