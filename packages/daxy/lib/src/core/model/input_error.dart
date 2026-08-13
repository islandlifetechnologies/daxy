import 'package:daxy/src/core/model/stream_notifier.dart';

class InputError extends StreamNotifier<void> {
  var _error = '';

  String get error => _error;
  set error(String error) {
    _error = error.trim();
    notifyListeners(null);
  }
}
