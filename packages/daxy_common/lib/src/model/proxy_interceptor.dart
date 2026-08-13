import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:uuid/uuid.dart';

part 'proxy_interceptor.g.dart';

@JsonSerializable(explicitToJson: true)
class ProxyInterceptor implements Comparable<ProxyInterceptor>, Jsonable {
  ProxyInterceptor({
    required this.conditions,
    this.description,
    this.enabled = true,
    String? id,
    this.interceptorName,
    this.on = ProxyOnType.request,
    required this.plugin,
    required this.responder,
    DateTime? timestamp,
    required this.uri,
    required this.variables,
  }) : id = id ?? const Uuid().v4(),
       timestamp = timestamp ?? DateTime.now();

  factory ProxyInterceptor.empty() => ProxyInterceptor(
    conditions: [],
    plugin: '.*',
    responder: InterceptorResponder(
      context: const {},
      respondTo: ProxyOnType.request,
    ),
    uri: '.*',
    variables: {},
  );

  factory ProxyInterceptor.fromJson(Map<String, dynamic> json) =>
      _$ProxyInterceptorFromJson(json);

  final List<InterceptorCondition> conditions;
  final String? description;
  final bool enabled;
  final String id;
  final String? interceptorName;
  final ProxyOnType on;
  final String plugin;
  final InterceptorResponder responder;
  final DateTime timestamp;
  final String uri;
  final Map<String, dynamic> variables;

  String get display =>
      '[$plugin]: ${interceptorName ?? ''}${interceptorName == null ? uri : ''}';

  @override
  int compareTo(ProxyInterceptor other) {
    var result = _compareStrings(plugin, other.plugin);

    if (result == 0) {
      result = _compareStrings(interceptorName, other.interceptorName);
    }

    if (result == 0) {
      result = _compareStrings(uri.toString(), other.uri.toString());
    }

    return result;
  }

  ProxyInterceptor copyWith({
    List<InterceptorCondition>? conditions,
    String? description,
    bool? enabled,
    String? id,
    String? interceptorName,
    ProxyOnType? on,
    String? plugin,
    InterceptorResponder? responder,
    DateTime? timestamp,
    String? uri,
    Map<String, dynamic>? variables,
  }) => ProxyInterceptor(
    conditions: conditions ?? this.conditions,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
    id: id ?? this.id,
    interceptorName: interceptorName ?? this.interceptorName,
    on: on ?? this.on,
    plugin: plugin ?? this.plugin,
    responder: responder ?? this.responder,
    timestamp: timestamp ?? this.timestamp,
    uri: uri ?? this.uri,
    variables: variables ?? this.variables,
  );

  @override
  Map<String, dynamic> toJson() => _$ProxyInterceptorToJson(this);

  @override
  String toString() => display;

  int _compareStrings(String? a, String? b, {int nullDirection = 1}) {
    a = a?.toLowerCase();
    b = b?.toLowerCase();
    var result = 0;
    if (a != null && b != null) {
      result = a.compareTo(b);
    } else if (a == null && b != null) {
      result = nullDirection;
    } else if (a != null && b == null) {
      result = -1 * nullDirection;
    }

    return result;
  }
}
