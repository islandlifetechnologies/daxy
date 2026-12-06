// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attach_params.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

AttachParams _$AttachParamsFromJson(Map<String, dynamic> json) => AttachParams(
  name: json['name'] as String?,
  type: $enumDecode(_$AttachTypeEnumMap, json['type']),
);

Map<String, dynamic> _$AttachParamsToJson(AttachParams instance) =>
    <String, dynamic>{
      'type': _$AttachTypeEnumMap[instance.type]!,
      'name': instance.name,
    };

const _$AttachTypeEnumMap = {
  AttachType.application: 'application',
  AttachType.gui: 'gui',
  AttachType.headless: 'headless',
};
