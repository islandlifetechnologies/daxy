// ignore_for_file: avoid_print

import 'dart:async';

import 'package:logging/logging.dart';

typedef LogPrinter = String Function(LogRecord record);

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

class LoggingService {
  LoggingService({
    Logger? baseLogger,
    this.level = Level.INFO,
    this.printer = _defaultPrinter,
  }) : baseLogger = baseLogger ?? Logger.root;

  final Logger baseLogger;
  final Level level;
  final LogPrinter printer;

  late final StreamSubscription _sub;

  Future<void> initialize() async {
    _sub = baseLogger.onRecord.listen(
      (record) => print(printer(record).trim()),
    );
    baseLogger.level = level;
  }

  Future<void> dispose() async {
    // ignore: unawaited_futures
    _sub.cancel();
  }
}
