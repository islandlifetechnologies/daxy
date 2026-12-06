import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:logging/logging.dart';

/// The GUI-side, editable store of interceptors.
///
/// It mirrors the server's persisted interceptors: the [DaxyService] repopulates
/// it via [reload] when a persistence-change notification arrives, and the
/// interceptor screen edits entries in place.
class InterceptorRepository({Logger? logger}) extends StreamNotifier<void> {
  /// The interceptors keyed by id.
  final Map<String, ProxyInterceptor> _interceptors = {};

  /// An unmodifiable view of the interceptors keyed by id.
  Map<String, ProxyInterceptor> get interceptors =>
      Map.unmodifiable(_interceptors);

  /// The interceptors sorted by their natural ordering ([ProxyInterceptor]
  /// implements [Comparable]).
  List<ProxyInterceptor> get sortedInterceptors {
    final interceptors = _interceptors.values.toList();
    interceptors.sort();

    return interceptors;
  }

  /// Replaces the entire set of interceptors from a server-provided [records]
  /// map and notifies listeners.
  void reload(Map<String, dynamic> records) {
    _interceptors.clear();
    for (final entry in records.entries) {
      _interceptors[entry.key] = ProxyInterceptor.fromJson(entry.value);
    }
    notifyListeners(null);
  }

  /// Removes the interceptor with [id] and notifies listeners.
  void remove(String id) {
    _interceptors.remove(id);
    notifyListeners(null);
  }
}
