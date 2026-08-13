import 'dart:async';

import 'package:meta/meta.dart';

abstract class StreamNotifier<T> {
  final _streamController = StreamController<T>.broadcast();

  @mustCallSuper
  void dispose() {
    _streamController.close();
  }

  void notifyListeners(T value) => _streamController.add(value);

  Stream<T> toStream() => _streamController.stream;
}
