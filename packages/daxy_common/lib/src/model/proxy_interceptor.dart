import 'package:clock/clock.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:uuid/uuid.dart';

part 'proxy_interceptor.g.dart';

@JsonSerializable(explicitToJson: true)
class ProxyInterceptor({
  /// The conditions that must all be satisfied for this interceptor to match.
  required final List<InterceptorCondition> conditions,
  /// An optional free-form human description of what this interceptor does.
  final String? description,
  /// Whether this interceptor participates in matching.  Disabled interceptors
  /// are skipped by the server.
  final bool enabled = true,
  String? id,
  /// An optional human label shown in the GUI; when absent, [display] falls back
  /// to the [uri].
  final String? interceptorName,
  /// Whether this interceptor acts on the request side or the response side.
  final ProxyOnType on = ProxyOnType.request,
  /// The plugin this interceptor applies to, matched as a regular expression.
  required final String plugin,
  /// The action taken (context, delay, response side) when this interceptor
  /// matches.
  required final InterceptorResponder responder,
  DateTime? timestamp,
  /// The URI this interceptor applies to, matched as a regular expression.
  required final String uri,
  /// Transient variables this interceptor creates or modifies when it matches.
  required final Map<String, dynamic> variables,
}) implements Comparable<ProxyInterceptor>, Jsonable {
  this
    : id = id ?? const Uuid().v4(),
      timestamp = timestamp ?? clock.now();

  /// Builds a permissive interceptor that matches everything (`.*` for plugin
  /// and uri) with no conditions and an empty request-side responder.  Useful as
  /// a starting point in editors.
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

  /// A stable, globally unique identifier for this interceptor.
  final String id;

  /// When this interceptor was created.
  final DateTime timestamp;

  /// The human-facing label: the plugin, then the name (or, when the name is
  /// absent, the [uri]).
  String get display =>
      '[$plugin]: ${interceptorName ?? ''}${interceptorName == null ? uri : ''}';

  @override
  int compareTo(ProxyInterceptor other) {
    var result = _compareStrings(plugin, other.plugin);

    // Tie-break on the interceptor name, then on the URI, when earlier keys are
    // equal.
    if (result == 0) {
      result = _compareStrings(interceptorName, other.interceptorName);
    }

    if (result == 0) {
      result = _compareStrings(uri.toString(), other.uri.toString());
    }

    return result;
  }

  /// Returns a copy of this interceptor with any supplied fields replaced.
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

  /// Case-insensitive string comparison for ordering, with a configurable
  /// direction for nulls (nulls sort after non-nulls by default).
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
