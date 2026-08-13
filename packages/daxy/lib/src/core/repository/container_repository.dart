import 'package:collection/collection.dart';
import 'package:daxy/src/core/model/daxy_proxy_entry_container.dart';
import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy_common/daxy_common.dart';

class ContainerRepository extends StreamNotifier<void> {
  final _containers = <DaxyProxyEntryContainer>[];

  List<DaxyProxyEntryContainer> get containers =>
      List.unmodifiable(_containers);

  void attachRequest(DaxyProxyEntry request) {
    _containers.add(DaxyProxyEntryContainer(request: request));
    notifyListeners(null);
  }

  void attachResponse(DaxyProxyEntry response) {
    final req = _containers.where((c) => c.id == response.id).firstOrNull;

    if (req != null) {
      req.response = response;
      // notifyListeners();
    }
  }

  void clear() {
    _containers.clear();
    notifyListeners(null);
  }

  void intercepted({
    required String interceptorId,
    required String requestId,
  }) => _containers.firstWhereOrNull((e) => e.id == requestId)?.interceptor =
      interceptorId;

  void remove(String id) {
    final count = _containers.length;
    _containers.removeWhere((c) => c.id == id);

    if (_containers.length != count) {
      notifyListeners(null);
    }
  }
}
