import 'dart:convert';
import 'dart:typed_data';

import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

part 'daxy_proxy_entry.g.dart';

@JsonSerializable(explicitToJson: true)
class DaxyProxyEntry implements Jsonable {
  DaxyProxyEntry({
    required this.context,
    String? id,
    required this.method,
    required this.plugin,
    DateTime? timestamp,
    required this.uri,
  }) : id = id ?? const Uuid().v4(),
       timestamp = DateTime.now();

  factory DaxyProxyEntry.fromJson(Map<String, dynamic> json) =>
      _$DaxyProxyEntryFromJson(json);

  factory DaxyProxyEntry.fromRequest(DaxyProxyEntry request) => DaxyProxyEntry(
    context: {},
    method: request.method,
    plugin: request.plugin,
    uri: request.uri,
  );

  final Map<String, dynamic> context;
  final String id;
  final String method;
  final String plugin;
  final DateTime timestamp;
  final Uri uri;

  Map<String, dynamic> get fullContext => {
    'uri': uri.toString(),
    'method': method,
    ...context,
  };

  Uint8List? asBytes(String key) {
    final value = context[key];
    Uint8List? result;

    if (value != null) {
      try {
        result = base64.decode(value);
      } catch (_) {
        result = utf8.encode(value.toString());
      }
    }

    return result;
  }

  dynamic asJson(String key) {
    final value = context[key];
    dynamic result;

    if (value is Map || value is List) {
      result = value;
    } else if (value != null) {
      try {
        result = json.decode(value);
      } catch (e, stack) {
        Logger.root.finest(result);
        Logger.root.severe('Error', e, stack);
      }
    }

    return result;
  }

  DaxyProxyEntry copyWith({Map<String, dynamic>? context, String? id}) =>
      DaxyProxyEntry(
        context: context ?? this.context,
        id: id ?? this.id,
        method: method,
        plugin: plugin,
        uri: uri,
      );

  int size(String key) => asBytes(key)?.length ?? 0;

  @override
  Map<String, dynamic> toJson() => _$DaxyProxyEntryToJson(this);
}
