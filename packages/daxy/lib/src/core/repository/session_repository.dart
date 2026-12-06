import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy/src/core/model/tabs.dart';
import 'package:daxy_common/daxy_common.dart';

/// Holds the GUI's transient selection and navigation state.
///
/// Unlike the other repositories, this tracks ephemeral UI state (which request
/// is selected, which tab is active, the interceptor being edited) rather than
/// data mirrored from the server.
class SessionRepository() extends StreamNotifier<void> {
  String? _selectedRequestId;
  int _selectedTabIndex = Tabs.proxy.index;
  var _workingInterceptor = ProxyInterceptor.empty();

  /// The id of the request currently selected in the request list, or `null`.
  String? get selectedRequestId => _selectedRequestId;

  /// The index of the currently active tab.
  int get selectedTabIndex => _selectedTabIndex;

  /// The interceptor currently being edited in the interceptor screen.
  ProxyInterceptor get workingInterceptor => _workingInterceptor;

  /// Sets the selected request id, only notifying listeners when it actually
  /// changes.
  set selectedRequestId(String? selectedRequestId) {
    if (_selectedRequestId != selectedRequestId) {
      _selectedRequestId = selectedRequestId;
      notifyListeners(null);
    }
  }

  /// Sets the active tab index and notifies listeners.
  set selectedTabIndex(int idx) {
    _selectedTabIndex = idx;
    notifyListeners(null);
  }

  /// Sets the [workingInterceptor] and notifies listeners.
  set workingInterceptor(ProxyInterceptor interceptor) {
    _workingInterceptor = interceptor;
    notifyListeners(null);
  }
}
