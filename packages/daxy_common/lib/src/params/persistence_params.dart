import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'persistence_params.g.dart';

/// Parameters sent between the server and the Daxy GUI for when persisted data
/// has changed.
@JsonSerializable(explicitToJson: true)
class PersistenceParams implements Jsonable {
  PersistenceParams({
    required this.collection,
    this.key,
    required this.mode,
    this.value,
  });

  factory PersistenceParams.fromJson(Map<String, dynamic> json) =>
      _$PersistenceParamsFromJson(json);

  /// The collection that has changed.
  final PersistCollection collection;

  /// The key / id for the specific document that has changed.  Omitted if the
  /// change applies to the entire collection.
  final String? key;

  /// The mode to inform the other side.
  final PersistMode mode;

  /// The persisted value / values.
  final dynamic value;

  @override
  Map<String, dynamic> toJson() => _$PersistenceParamsToJson(this);
}

enum PersistMode { delete, deleteAll, read, readAll, write }
