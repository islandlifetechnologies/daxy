import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:uuid/uuid.dart';

part 'interceptor_responder.g.dart';

@JsonSerializable(explicitToJson: true)
class InterceptorResponder implements Jsonable {
  InterceptorResponder({
    required this.context,
    this.delay = Duration.zero,
    String? id,
    required this.respondTo,
  }) : id = id ?? const Uuid().v4();

  factory InterceptorResponder.fromJson(Map<String, dynamic> json) =>
      _$InterceptorResponderFromJson(json);

  final Map<String, dynamic> context;
  final Duration delay;
  final String id;
  final ProxyOnType respondTo;

  InterceptorResponder copyWith({
    Map<String, dynamic>? context,
    Duration? delay,
    String? id,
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
