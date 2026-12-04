// ignore_for_file: avoid_print

import 'dart:async';

import 'package:logging/logging.dart';

/// Formats a [LogRecord] into a single display string.
typedef LogPrinter = String Function(LogRecord record);

/// The default [LogPrinter]: a timestamped, level-prefixed line followed by any
/// error and stack trace.
String _defaultPrinter(LogRecord record) {
  final buf = StringBuffer();

  buf.writeln(
    '${record.time.toIso8601String()}: ${record.level}: ${record.loggerName} - ${record.message}',
  );

  for (final l in [record.error, record.stackTrace]) {
    if (l != null) {
      buf.writeln(l.toString());
    }
  }

  return buf.toString();
}

/// Wires a [Logger]'s output to a [LogPrinter] (defaulting to the console).
class LoggingService({
  Logger? baseLogger,

  /// The minimum level of records to print.
  final Level level = Level.INFO,

  /// Formats and emits each captured record.
  final LogPrinter printer = _defaultPrinter,
}) {
  this : baseLogger = baseLogger ?? Logger.root;

  /// The logger whose records are captured and printed.
  final Logger baseLogger;

  late final StreamSubscription _sub;

  /// Stops listening to [baseLogger].
  Future<void> dispose() async {
    // ignore: unawaited_futures
    _sub.cancel();
  }

  /// Starts listening to [baseLogger] and applies the configured [level].
  Future<void> initialize() async {
    _sub = baseLogger.onRecord.listen(
      (record) => print(printer(record).trim()),
    );
    baseLogger.level = level;
  }
}
