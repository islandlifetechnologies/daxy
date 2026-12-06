import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:uuid/uuid.dart';

part 'interceptor_condition.g.dart';

/// A single matching rule within a [ProxyInterceptor].
///
/// A condition is evaluated against a request (and optionally a response) by the
/// server's interceptor extension.  The [contextPath] resolves a value out of
/// the current [InterceptorContext] while the [criteria] describes what that
/// value must look like for the interceptor to match.  Conditions are stored and
/// moved between the GUI and server, so they are [Jsonable].
@JsonSerializable(explicitToJson: true)
class InterceptorCondition({
  /// The path (often a template expression or JSON path) into the interceptor
  /// context whose value is resolved and then compared against [criteria].
  required final String contextPath,

  /// The value the resolved [contextPath] must satisfy.  When this begins with
  /// `${` it is treated as a template expression; otherwise it is treated as a
  /// regular expression that the resolved value must match.
  required final String criteria,
  String? id,
  // required String key,
}) implements Jsonable {
  this : id = id ?? Uuid().v4();

  /// Builds a condition with empty [contextPath] and [criteria].
  ///
  /// Such a condition is not [valid] until both fields are filled in, which
  /// makes it convenient for editors that start from a blank slate.
  factory InterceptorCondition.empty() =>
      InterceptorCondition(contextPath: '', criteria: '');

  factory InterceptorCondition.fromJson(Map<String, dynamic> input) =>
      _$InterceptorConditionFromJson(input);

  /// A stable, globally unique identifier for this condition.
  final String id;

  /// Whether this condition is complete enough to be evaluated.  A condition is
  /// only valid when both the [contextPath] and [criteria] are non-empty.
  bool get valid => contextPath.isNotEmpty && criteria.isNotEmpty;

  /// Returns a copy of this condition with any of the supplied fields replaced,
  /// leaving unspecified fields unchanged.
  InterceptorCondition copyWith({
    String? contextPath,
    String? criteria,
    String? id,
  }) => InterceptorCondition(
    contextPath: contextPath ?? this.contextPath,
    criteria: criteria ?? this.criteria,
    id: id ?? this.id,
  );

  @override
  Map<String, dynamic> toJson() => _$InterceptorConditionToJson(this);
}
