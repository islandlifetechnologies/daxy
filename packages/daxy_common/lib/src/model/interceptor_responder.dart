import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:uuid/uuid.dart';

part 'interceptor_responder.g.dart';

@JsonSerializable(explicitToJson: true)
class InterceptorResponder({
  /// The context produced when the interceptor matches.  Values are template
  /// expressions that are evaluated (against the current [InterceptorContext])
  /// before being applied to the request or response.
  required final Map<String, dynamic> context,

  /// How long to wait before emitting the response, letting the GUI observe the
  /// delay.  Defaults to no delay.
  final Duration delay = Duration.zero,
  String? id,

  /// Whether this responder produces a request-side or response-side result.
  required final ProxyOnType respondTo,
}) implements Jsonable {
  this : id = id ?? const Uuid().v4();

  factory InterceptorResponder.fromJson(Map<String, dynamic> json) =>
      _$InterceptorResponderFromJson(json);

  /// A stable, globally unique identifier for this responder.
  final String id;

  /// Returns a copy of this responder with any supplied fields replaced.
  InterceptorResponder copyWith({
    Map<String, dynamic>? context,
    Duration? delay,
    String? id,
    // Reserved for future prompting behavior; currently ignored.
    bool? prompt,
    ProxyOnType? respondTo,
  }) => InterceptorResponder(
    context: context ?? this.context,
    delay: delay ?? this.delay,
    id: id ?? this.id,
    respondTo: respondTo ?? this.respondTo,
  );

  @override
  Map<String, dynamic> toJson() => _$InterceptorResponderToJson(this);
}
