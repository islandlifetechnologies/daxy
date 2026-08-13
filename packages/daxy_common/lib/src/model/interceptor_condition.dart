import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:uuid/uuid.dart';

part 'interceptor_condition.g.dart';

@JsonSerializable(explicitToJson: true)
class InterceptorCondition implements Jsonable {
  InterceptorCondition({
    required this.contextPath,
    required this.criteria,
    String? id,
    // required String key,
  }) : id = id ?? Uuid().v4();

  factory InterceptorCondition.empty() =>
      InterceptorCondition(contextPath: '', criteria: '');

  factory InterceptorCondition.fromJson(Map<String, dynamic> input) =>
      _$InterceptorConditionFromJson(input);

  final String contextPath;
  final String criteria;
  final String id;

  InterceptorCondition copyWith({
    String? contextPath,
    String? criteria,
    String? id,
  }) => InterceptorCondition(
    contextPath: contextPath ?? this.contextPath,
    criteria: criteria ?? this.criteria,
    id: id ?? this.id,
  );

  bool get valid => contextPath.isNotEmpty && criteria.isNotEmpty;

  @override
  Map<String, dynamic> toJson() => _$InterceptorConditionToJson(this);
}
