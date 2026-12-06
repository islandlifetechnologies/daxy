import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'persistence_params.g.dart';

/// Parameters sent between the server and the Daxy GUI for when persisted data
/// has changed.
@JsonSerializable(explicitToJson: true)
class const PersistenceParams({
  /// The collection that has changed.
  required final PersistCollection collection,

  /// The key / id for the specific document that has changed.  Omitted if the
  /// change applies to the entire collection.
  final String? key,

  /// The mode to inform the other side.
  required final PersistMode mode,

  /// The persisted value / values.
  final dynamic value,
}) implements Jsonable {
  factory PersistenceParams.fromJson(Map<String, dynamic> json) =>
      _$PersistenceParamsFromJson(json);

  @override
  Map<String, dynamic> toJson() => _$PersistenceParamsToJson(this);
}

enum PersistMode {
  /// Remove a single persisted document (identified by the [key]).
  delete,

  /// Remove every document in the collection.
  deleteAll,

  /// Read a single persisted document (identified by the [key]).
  read,

  /// Read every document in the collection.
  readAll,

  /// Write a single persisted document.
  write,
}
