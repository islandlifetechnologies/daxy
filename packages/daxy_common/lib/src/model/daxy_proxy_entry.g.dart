// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'daxy_proxy_entry.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

DaxyProxyEntry _$DaxyProxyEntryFromJson(Map<String, dynamic> json) =>
    DaxyProxyEntry(
      context: json['context'] as Map<String, dynamic>,
      id: json['id'] as String?,
      method: json['method'] as String,
      plugin: json['plugin'] as String,
      timestamp: json['timestamp'] == null
          ? null
          : DateTime.parse(json['timestamp'] as String),
      uri: Uri.parse(json['uri'] as String),
    );

Map<String, dynamic> _$DaxyProxyEntryToJson(DaxyProxyEntry instance) =>
    <String, dynamic>{
      'context': instance.context,
      'method': instance.method,
      'plugin': instance.plugin,
      'uri': instance.uri.toString(),
      'id': instance.id,
      'timestamp': instance.timestamp.toIso8601String(),
    };
