import 'dart:async';

import 'package:meta/meta.dart';

/// A small observable base class backed by a broadcast [StreamController].
///
/// GUI-side repositories extend this so that the widget layer can subscribe to
/// changes via [toStream] and be notified of updates through [notifyListeners].
/// [dispose] must be called when the observer is no longer needed.
abstract class StreamNotifier<T>() {
  /// Broadcast stream that every [notifyListeners] call pushes onto.  A
  /// broadcast controller is used so any number of listeners may subscribe.
  final _streamController = StreamController<T>.broadcast();

  /// Closes the underlying stream.  Subclasses that own additional resources
  /// must call `super.dispose()`.
  @mustCallSuper
  void dispose() {
    _streamController.close();
  }

  /// Emits [value] to every listener of [toStream].
  void notifyListeners(T value) => _streamController.add(value);

  /// Returns the broadcast stream that listeners subscribe to.
  Stream<T> toStream() => _streamController.stream;
}
