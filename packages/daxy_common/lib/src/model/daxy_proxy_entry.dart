import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

part 'daxy_proxy_entry.g.dart';

@JsonSerializable(explicitToJson: true)
class DaxyProxyEntry({
  /// The raw payload map: headers, body, status, and plugin-specific fields.
  ///
  /// Decoding helpers ([asBytes], [asJson], [size]) read out of this map by key.
  required final Map<String, dynamic> context,
  String? id,

  /// The HTTP method (e.g. `GET`, `POST`) of the request this entry describes.
  required final String method,

  /// The plugin that produced this entry (e.g. `http`), which an interceptor
  /// matches against.
  required final String plugin,
  DateTime? timestamp,

  /// The target of the request; an interceptor matches this via a regex or an
  /// exact string.
  required final Uri uri,
}) implements Jsonable {
  this
    : id = id ?? const Uuid().v4(),
      // Stamp the moment of capture when the caller does not supply one.
      timestamp = clock.now();

  factory DaxyProxyEntry.fromJson(Map<String, dynamic> json) =>
      _$DaxyProxyEntryFromJson(json);

  /// Builds an entry that mirrors the [request] header fields but with an empty
  /// [context].  This is how the server creates the initial request-side entry
  /// (and later the response-side entry) before a real body is attached.
  factory DaxyProxyEntry.fromRequest(DaxyProxyEntry request) => DaxyProxyEntry(
    context: {},
    method: request.method,
    plugin: request.plugin,
    uri: request.uri,
  );

  /// A stable, globally unique identifier for this entry.
  final String id;

  /// When this entry was captured.
  final DateTime timestamp;

  /// The [context] augmented with the top-level fields, which is what an
  /// interceptor's template context is built from.  [context] wins any key that
  /// already exists.
  Map<String, dynamic> get fullContext => {
    'uri': uri.toString(),
    'method': method,
    ...context,
  };

  /// Decodes the [key] entry of [context] into bytes.
  ///
  /// Values are first treated as base64; if that fails, the raw string is UTF-8
  /// encoded so a plain-text body still round-trips.
  Uint8List? asBytes(String key) {
    final value = context[key];
    Uint8List? result;

    if (value != null) {
      try {
        result = base64.decode(value);
      } catch (_) {
        // Fall back to treating the stored value as a plain string.
        result = utf8.encode(value.toString());
      }
    }

    return result;
  }

  /// Decodes the [key] entry of [context] into a JSON value, returning the raw
  /// map/list when it is already decoded and `null` when nothing is present or
  /// the stored text is not valid JSON.
  dynamic asJson(String key) {
    final value = context[key];
    dynamic result;

    if (value is Map || value is List) {
      result = value;
    } else if (value != null) {
      try {
        result = json.decode(value);
      } catch (e, stack) {
        // Surface the parse failure without aborting the interceptor evaluation.
        Logger.root.finest(result);
        Logger.root.severe('Error', e, stack);
      }
    }

    return result;
  }

  /// Returns a copy of this entry, replacing only the supplied [context] and/or
  /// [id] and preserving the remaining fields.
  DaxyProxyEntry copyWith({Map<String, dynamic>? context, String? id}) =>
      DaxyProxyEntry(
        context: context ?? this.context,
        id: id ?? this.id,
        method: method,
        plugin: plugin,
        uri: uri,
      );

  /// The decoded size, in bytes, of the [key] entry of [context], or `0` when
  /// that key is absent or cannot be decoded.
  int size(String key) => asBytes(key)?.length ?? 0;

  @override
  Map<String, dynamic> toJson() => _$DaxyProxyEntryToJson(this);
}
