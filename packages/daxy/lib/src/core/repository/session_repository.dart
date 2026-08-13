import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy_common/daxy_common.dart';

class SessionRepository extends StreamNotifier<void> {
  String? _selectedRequestId;
  int _selectedTabIndex = Tabs.proxy.index;
  var _workingInterceptor = ProxyInterceptor.empty();

  String? get selectedRequestId => _selectedRequestId;
  set selectedRequestId(String? selectedRequestId) {
    if (_selectedRequestId != selectedRequestId) {
      _selectedRequestId = selectedRequestId;
      notifyListeners(null);
    }
  }

  int get selectedTabIndex => _selectedTabIndex;
  set selectedTabIndex(int idx) {
    _selectedTabIndex = idx;
    notifyListeners(null);
  }

  ProxyInterceptor get workingInterceptor => _workingInterceptor;
  set workingInterceptor(ProxyInterceptor interceptor) {
    _workingInterceptor = interceptor;
    notifyListeners(null);
  }
}
