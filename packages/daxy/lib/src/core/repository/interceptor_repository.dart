import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:logging/logging.dart';

class InterceptorRepository extends StreamNotifier<void> {
  InterceptorRepository({Logger? logger});

  final Map<String, ProxyInterceptor> _interceptors = {};

  Map<String, ProxyInterceptor> get interceptors =>
      Map.unmodifiable(_interceptors);

  List<ProxyInterceptor> get sortedInterceptors {
    final interceptors = _interceptors.values.toList();
    interceptors.sort();

    return interceptors;
  }

  void reload(Map<String, dynamic> records) {
    _interceptors.clear();
    for (final entry in records.entries) {
      _interceptors[entry.key] = ProxyInterceptor.fromJson(entry.value);
    }
    notifyListeners(null);
  }

  void remove(String id) {
    _interceptors.remove(id);
    notifyListeners(null);
  }
}
