import 'package:daxy/src/core/app/daxy.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:logging/logging.dart';

void main() {
  startApp();
}

void startApp() async {
  Logger.root.onRecord.listen((record) {
    debugPrint(
      '${record.time}: [${record.level.name}]: [${record.loggerName}]: ${record.message}',
    );

    final error = record.error;
    final stack = record.stackTrace;
    if (error != null) {
      debugPrint(error.toString());
    }
    if (stack != null) {
      debugPrint(stack.toString());
    }
  });

  Logger.root.level = kDebugMode ? Level.ALL : Level.INFO;

  runApp(Daxy());
}
