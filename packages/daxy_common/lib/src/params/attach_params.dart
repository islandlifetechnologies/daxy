import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'attach_params.g.dart';

/// Parameters sent by either the Daxy GUI or application to the server informing
/// the server that it has connected and is ready to be attached to request
/// handling.
@JsonSerializable(explicitToJson: true)
class AttachParams({
  String? name,

  /// The type of client attaching to the server.
  required final AttachType type,
}) implements Jsonable {
  this : name = name ?? type.toString();

  factory AttachParams.fromJson(Map<String, dynamic> map) =>
      _$AttachParamsFromJson(map);

  /// The name of the item being attached.  This is purely optional.
  final String name;

  @override
  Map<String, dynamic> toJson() => _$AttachParamsToJson(this);
}

/// The kind of client that is attaching to the server.
enum AttachType {
  /// The application being proxied, using `daxy_client` (often via a plugin).
  application,

  /// The Daxy GUI (the Flutter app).
  gui,

  /// A headless client observing notifications from the Daxy server.
  headless,
}
