import 'package:daxy/src/core/model/stream_notifier.dart';

/// A single, observable input-validation error message.
///
/// Listeners can subscribe via [toStream] to re-render when a new [error] is
/// set, which is how form fields surface validation feedback.
class InputError() extends StreamNotifier<void> {
  var _error = '';

  /// The current error text, or the empty string when there is no error.
  String get error => _error;

  /// Sets the [error], trimming surrounding whitespace and notifying listeners.
  set error(String error) {
    _error = error.trim();
    notifyListeners(null);
  }
}
