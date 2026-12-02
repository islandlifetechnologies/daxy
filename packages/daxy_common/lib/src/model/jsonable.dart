/// Marker for types that can be serialized to and from JSON.
///
/// The RPC bridge only ever moves [Jsonable] objects across the wire, so every
/// model and params type in `daxy_common` implements it and gets a generated
/// `fromJson`/`toJson` (via `json_serializable`) living in the matching
/// `*.g.dart` part file.
abstract class const Jsonable._() {
  /// Serializes this instance to a JSON-compatible map.
  Map<String, dynamic> toJson();
}
