// ignore_for_file: avoid_print

import 'dart:io';

import 'package:args/args.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:daxy_server/src/model/template_context.dart';
import 'package:logging/logging.dart';

void main(List<String> args) async {
  var defaultDataDir = '~/.daxy_server/data';
  var defaultLogLevel = 'INFO';
  assert(() {
    defaultDataDir = 'data';
    defaultLogLevel = 'FINEST';
    return true;
  }());

  final parser = ArgParser()
    ..addOption(
      'data',
      defaultsTo: defaultDataDir,
      help: 'Path to where the data is to be stored',
    )
    ..addOption('ip', defaultsTo: '0.0.0.0', help: 'IP Address to listen to')
    ..addOption('port', defaultsTo: '5433', help: 'Port to listen to')
    ..addOption(
      'logging',
      allowed: Level.LEVELS.map((l) => l.name).toList(),
      defaultsTo: defaultLogLevel,
      help: 'Log level to use for the logger',
    )
    ..addFlag('help', abbr: 'h', negatable: false);

  final params = parser.parse(args);

  if (params['help'] == true) {
    print(parser.usage);
    exit(0);
  }

  final server = DaxyServer(
    loggingService: LoggingService(
      level: Level.LEVELS.firstWhere((l) => l.name == params['logging']),
    ),
    intersceptorFactory: () =>
        InterceptorRepository(templateContext: DefaultTemplateContext()),
    persistenceFactory: ({required PersistenceChanged onChanged}) =>
        PersistenceRepository(
          onChanged: onChanged,
          root: Directory(params['data']),
        ),
    variableFactory: () => VariableRepository(),
  );

  await server.serve(
    address: InternetAddress(params['ip']),
    port: int.tryParse(params['port']) ?? 5433,
  );
}
