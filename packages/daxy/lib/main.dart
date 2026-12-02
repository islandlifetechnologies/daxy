import 'package:daxy/src/core/app/daxy.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  startApp();
}

/// Wires up global logging and launches the [Daxy] root widget.
///
/// A single root [Logger] listener forwards every log record to
/// [debugPrint] so the logs surface in the Flutter console.  The log level is
/// more verbose in debug builds ([Level.ALL]) and quieter in release builds
/// ([Level.INFO]).
void startApp() async {
  Logger.root.onRecord.listen((record) {
    debugPrint(
      '${record.time}: [${record.level.name}]: [${record.loggerName}]: ${record.message}',
    );

    // A record may carry an attached error and/or stack trace, which are
    // printed on their own lines for readability.
    final error = record.error;
    final stack = record.stackTrace;
    if (error != null) {
      debugPrint(error.toString());
    }
    if (stack != null) {
      debugPrint(stack.toString());
    }
  });

  // Debug builds capture everything; release builds only surface info and above.
  Logger.root.level = kDebugMode ? Level.ALL : Level.INFO;

  runApp(Daxy());
}
