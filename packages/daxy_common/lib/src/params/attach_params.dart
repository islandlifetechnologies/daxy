import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'attach_params.g.dart';

/// Parameters sent by ehter the Daxy GUI or application to the server informing
/// the server that it has connected and is ready to be attached to request
/// handling.
@JsonSerializable(explicitToJson: true)
class AttachParams implements Jsonable {
  AttachParams({String? name, required this.type})
    : name = name ?? type.toString();

  factory AttachParams.fromJson(Map<String, dynamic> map) =>
      _$AttachParamsFromJson(map);

  /// The name of the item being attached.  This is purely optional.
  final String name;

  /// The type of client attaching to the server.
  final AttachType type;

  @override
  Map<String, dynamic> toJson() => _$AttachParamsToJson(this);
}

enum AttachType { application, gui }
