// ignore_for_file: avoid_print

import 'dart:io';

import 'package:args/args.dart';
import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:daxy_server/src/model/template_context.dart';
import 'package:io_ext/io_ext.dart';
import 'package:logging/logging.dart';

/// Entry point that constructs and serves a [DaxyServer].
///
/// Parses `--config` and `--data` command-line options, loads (or creates) the
/// `config.yaml` file, wires together the [LoggingService], interceptor,
/// persistence, and variable repositories via their factory functions, and
/// starts the WebSocket server and HTTP proxy.
void main(List<String> args, {Map<String, String>? env}) async {
  env ??= Platform.environment;
  final homeDir = env['HOME'] ?? env['USERPROFILE'];
  var defaultDaxyDir = '$homeDir/.daxy/';
  var defaultLogLevel = 'INFO';

  // The assert body runs only in debug (VM) mode, switching to a local `data`
  // directory and verbose logging for development.
  assert(() {
    defaultDaxyDir = '.';
    defaultLogLevel = 'FINEST';
    return true;
  }());

  final parser = ArgParser()
    ..addOption(
      'config',
      defaultsTo: '$defaultDaxyDir/config.yaml',
      help: 'Path to the config file to use (optional)',
    )
    ..addOption(
      'data',
      defaultsTo: '$defaultDaxyDir/data',
      help: 'Path to where the data is to be stored',
    )
    ..addFlag('help', abbr: 'h', negatable: false);

  final params = parser.parse(args);

  if (params['help'] == true) {
    print(parser.usage);
    exit(0);
  }

  final configFile = fs.file(params['config'] as String);
  final config = ServerConfig.loadOrCreate(
    configFile,
    defaultLogLevel: defaultLogLevel,
  );

  final CertificateAuthority ca;
  try {
    (ca, _) = CertificateHelper.loadCa(configPath: configFile.path);
  } on StateError catch (e) {
    stderr.writeln(e.message);
    exit(1);
  }

  final level = Level.LEVELS.firstWhere(
    (l) => l.name.toUpperCase() == config.logging.toUpperCase(),
    orElse: () => Level.INFO,
  );

  final server = DaxyServer(
    intersceptorFactory: () =>
        InterceptorRepository(templateContext: DefaultTemplateContext()),
    loggingService: LoggingService(level: level),
    persistenceFactory: ({required PersistenceChanged onChanged}) =>
        PersistenceRepository(
          onChanged: onChanged,
          root: fs.directory(params['data'] as String),
        ),
    variableFactory: () => VariableRepository(),
  );

  await server.serve(
    address: InternetAddress(config.ip),
    ca: ca,
    port: config.port,
    proxyPort: config.proxyPort,
  );
}
