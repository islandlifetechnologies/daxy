// ignore_for_file: avoid_print

import 'dart:io';

import 'package:args/args.dart';
import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:io_ext/io_ext.dart';
import 'package:logging/logging.dart';

/// CLI utility for generating and installing the Daxy CA certificate using the
/// `config.yaml` file.
///
/// Supports two commands:
/// - `generate`: Generates a new CA certificate and private key and writes them
///   into `config.yaml`.
/// - `install`: Installs the CA certificate from `config.yaml` into the OS
///   trust store, generating and saving the certificate first if one does not
///   yet exist in `config.yaml`.
Future<void> main(
  List<String> args, {
  Map<String, String>? env,
  Future<void> Function(CertificateAuthority ca, File configFile)? onInstall,
}) async {
  env ??= Platform.environment;
  final homeDir = env['HOME'] ?? env['USERPROFILE'];
  var defaultDaxyDir = '$homeDir/.daxy/';
  var defaultLogLevel = 'INFO';

  assert(() {
    defaultDaxyDir = '.';
    defaultLogLevel = 'FINEST';
    return true;
  }());

  ArgParser configureOptions(
    ArgParser argParser, {
    required String defaultConfigPath,
  }) => argParser
    ..addOption(
      'config',
      defaultsTo: defaultConfigPath,
      help: 'Path to the config file to use (optional)',
    )
    ..addOption(
      'subject',
      defaultsTo: CertificateAuthority.defaultSubject,
      help: 'Subject distinguished name (DN) for the CA certificate',
    )
    ..addOption(
      'key-size',
      aliases: const ['keySize'],
      defaultsTo: CertificateAuthority.defaultKeySize.toString(),
      help: 'RSA key size in bits for the CA private key',
    )
    ..addOption(
      'validity-days',
      aliases: const ['validityDays'],
      defaultsTo: CertificateAuthority.defaultValidityDays.toString(),
      help: 'Number of days the generated CA certificate is valid for',
    )
    ..addFlag('help', abbr: 'h', negatable: false);

  final defaultConfigPath = '$defaultDaxyDir/config.yaml';

  final parser =
      configureOptions(ArgParser(), defaultConfigPath: defaultConfigPath)
        ..addCommand(
          'generate',
          configureOptions(ArgParser(), defaultConfigPath: defaultConfigPath),
        )
        ..addCommand(
          'install',
          configureOptions(ArgParser(), defaultConfigPath: defaultConfigPath),
        );

  final params = parser.parse(args);
  final command = params.command;

  if (params['help'] == true || command?['help'] == true) {
    print('Usage: dart pub run daxy_server:cert <generate|install> [options]');
    print(parser.usage);
    return;
  }

  if (command == null) {
    stderr.writeln('''
Missing command. Specify either "generate" or "install".
Usage: dart bin/cert.dart <generate|install> [options]
${parser.usage}''');
    exitCode = 1;
    return;
  }

  String resolveOption(String name) =>
      (command.wasParsed(name) ? command[name] : params[name]) as String;

  final configPath = resolveOption('config');
  final subject = resolveOption('subject');
  final keySize =
      int.tryParse(resolveOption('key-size')) ??
      CertificateAuthority.defaultKeySize;
  final validityDays =
      int.tryParse(resolveOption('validity-days')) ??
      CertificateAuthority.defaultValidityDays;

  final configFile = fs.file(configPath);
  final config = ServerConfig.loadOrCreate(
    configFile,
    defaultLogLevel: defaultLogLevel,
  );

  final level = Level.LEVELS.firstWhere(
    (l) => l.name.toUpperCase() == config.logging.toUpperCase(),
    orElse: () => Level.INFO,
  );
  final loggingService = LoggingService(level: level);
  await loggingService.initialize();

  try {
    switch (command.name) {
      case 'generate':
        CertificateHelper.generateCa(
          configPath: configFile.path,
          keySize: keySize,
          subject: subject,
          validityDays: validityDays,
        );
        break;
      case 'install':
        if (onInstall != null) {
          final (ca, file) = CertificateHelper.loadCa(
            configPath: configFile.path,
            generate: true,
            keySize: keySize,
            subject: subject,
            validityDays: validityDays,
          );
          await onInstall(ca, file);
        } else {
          await CertificateHelper.installCa(
            configPath: configFile.path,
            generate: true,
            keySize: keySize,
            subject: subject,
            validityDays: validityDays,
          );
        }
        break;
    }
  } finally {
    await loggingService.dispose();
  }
}
