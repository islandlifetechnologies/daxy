// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'persistence_params.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

PersistenceParams _$PersistenceParamsFromJson(Map<String, dynamic> json) =>
    PersistenceParams(
      collection: $enumDecode(_$PersistCollectionEnumMap, json['collection']),
      key: json['key'] as String?,
      mode: $enumDecode(_$PersistModeEnumMap, json['mode']),
      value: json['value'],
    );

Map<String, dynamic> _$PersistenceParamsToJson(PersistenceParams instance) =>
    <String, dynamic>{
      'collection': _$PersistCollectionEnumMap[instance.collection]!,
      'key': instance.key,
      'mode': _$PersistModeEnumMap[instance.mode]!,
      'value': instance.value,
    };

const _$PersistCollectionEnumMap = {
  PersistCollection.ignore: 'ignore',
  PersistCollection.interceptor: 'interceptor',
  PersistCollection.variable: 'variable',
};

const _$PersistModeEnumMap = {
  PersistMode.delete: 'delete',
  PersistMode.deleteAll: 'deleteAll',
  PersistMode.read: 'read',
  PersistMode.readAll: 'readAll',
  PersistMode.write: 'write',
};
