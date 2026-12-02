// ignore_for_file: avoid_print

import 'dart:io';

import 'package:args/args.dart';
import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:daxy_http_proxy/src/pubspec.dart';
import 'package:logging/logging.dart';

void main(List<String> args) async {
  hierarchicalLoggingEnabled = true;

  Logger.root.onRecord.listen((record) {
    final debugLogging = Logger.root.isLoggable(Level.FINE);
    if (debugLogging) {
      stderr.writeln(
        '${record.time.toIso8601String()} [${record.level.name.padRight(7)}] '
        '${record.loggerName}: ${record.message}',
      );
    } else {
      stderr.writeln(record.message);
    }
    if (record.error != null) stderr.writeln(record.error);
    if (record.stackTrace != null) stderr.writeln(record.stackTrace);
  });

  var defaultLevel = Level.INFO;
  assert(() {
    defaultLevel = Level.ALL;
    return true;
  }());

  final parser = ArgParser()
    ..addOption(
      'port',
      abbr: 'p',
      defaultsTo: '8888',
      help: 'Port to listen on.',
    )
    ..addOption(
      'host',
      defaultsTo: 'localhost',
      help: 'Address to bind to. Use "0.0.0.0" to listen on all interfaces.',
    )
    ..addOption(
      'config',
      defaultsTo: CertificateHelper.defaultConfigFile,
      help: 'Path to the YAML configuration file containing the CA certificate and key.',
    )
    ..addFlag(
      'generate-ca',
      defaultsTo: true,
      help: 'Generate a new CA key pair and write it to the config file.',
    )
    ..addOption(
      'log',
      abbr: 'l',
      allowed: Level.LEVELS.map((e) => e.name),
      defaultsTo: defaultLevel.name,
      help: 'Log level.',
    )
    ..addFlag(
      'help',
      abbr: 'h',
      help: 'Print usage and exit.',
      negatable: false,
    )
    ..addFlag(
      'install-ca',
      abbr: 'i',
      help: 'Install the CA certificate in your certificate trust store.',
      negatable: false,
    )
    ..addFlag(
      'version',
      abbr: 'v',
      help: 'Print the version information.',
      negatable: false,
    );

  final parsed = parser.parse(args);

  final help = parsed['help'] == true;
  final version = parsed['version'] == true;

  if (help || version) {
    print('proxy: ${kPubspec.version}');
    if (help) {
      print('Usage: dart bin/proxy.dart [options]');
      print(parser.usage);
    }
    exit(0);
  }

  final level = Level.LEVELS.firstWhere(
    (l) => l.name.toLowerCase() == (parsed['log'] as String).toLowerCase(),
    orElse: () => Level.INFO,
  );
  Logger.root.level = level;

  final logger = Logger('dart_proxy.main');

  // ------------------------------------------------------------------
  // Set up the Certificate Authority
  // ------------------------------------------------------------------
  final CertificateAuthority ca;
  try {
    (ca, _) = await CertificateHelper.loadOrGenerate(
      configPath: parsed['config'] as String,
      generate: parsed['generate-ca'] == true,
      install: parsed['install-ca'] == true,
    );
  } on StateError catch (e) {
    stderr.writeln(e.message);
    exit(1);
  }

  // ------------------------------------------------------------------
  // Start the proxy
  // ------------------------------------------------------------------
  final portArg = int.tryParse(parsed['port'] as String) ?? 8888;
  final hostArg = parsed['host'] as String;
  final address = hostArg == 'localhost'
      ? InternetAddress.loopbackIPv4
      : InternetAddress(hostArg);

  final server = ProxyServer(
    ProxyServerConfig(
      address: address,
      ca: ca,
      interceptors: [_LoggingInterceptor(logger)],
      port: portArg,
    ),
  );

  await server.start();

  logger.info('Proxy started on ${server.address!.host}:${server.port}');

  // Keep the process alive.
  await ProcessSignal.sigint.watch().first;
  logger.info('Shutting down…');
  await server.stop();
}

/// A simple built-in interceptor that logs every request/response.
class const _LoggingInterceptor(final Logger _logger) extends ProxyInterceptor {
  @override
  Future<ProxyRequest> onRequest(ProxyRequest request) async {
    _logger.info('→ ${request.method} ${request.url}');
    return request;
  }

  @override
  Future<ProxyResponse> onResponse(
    ProxyRequest request,
    ProxyResponse response,
  ) async {
    _logger.info('← ${response.statusCode} ${request.url}');
    return response;
  }
}
