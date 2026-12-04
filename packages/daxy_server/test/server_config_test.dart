import 'dart:async';
import 'dart:io';

import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:io_ext/io_ext.dart';
import 'package:test/test.dart';
import 'package:yaon/yaon.dart';

import '../bin/cert.dart' as cert_cli;

void main() {
  group('ServerConfig & cert CLI', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('daxy_config_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'creates default config.yaml on first launch and prints creation message',
      () {
        final configFile = fs.file('${tempDir.path}/config.yaml');
        final messages = <String>[];

        final config = ServerConfig.loadOrCreate(
          configFile,
          onCreated: messages.add,
        );

        expect(configFile.existsSync(), isTrue);
        expect(messages, hasLength(1));
        expect(messages.first, contains('Created default config file'));
        expect(config.ip, equals(ServerConfig.defaultIp));
        expect(config.port, equals(ServerConfig.defaultPort));
        expect(config.proxyPort, equals(ServerConfig.defaultProxyPort));
        expect(config.logging, equals(ServerConfig.defaultLogging));

        final parsed = yaon.parse(configFile.readAsStringSync()) as Map;
        expect(parsed['ip'], equals('0.0.0.0'));
        expect(parsed['port'], equals(5433));
        expect(parsed['proxyPort'], equals(8888));
        expect(parsed['logging'], equals('INFO'));
      },
    );

    test('loads existing config.yaml values without recreating or printing message', () {
      final configFile = fs.file('${tempDir.path}/config.yaml')
        ..writeAsStringSync(
          'ip: 127.0.0.1\n'
          'port: 6000\n'
          'proxyPort: 9090\n'
          'logging: FINE\n',
        );
      final messages = <String>[];

      final config = ServerConfig.loadOrCreate(
        configFile,
        onCreated: messages.add,
      );

      expect(messages, isEmpty);
      expect(config.ip, equals('127.0.0.1'));
      expect(config.port, equals(6000));
      expect(config.proxyPort, equals(9090));
      expect(config.logging, equals('FINE'));
    });

    test('cert.dart generate creates default config.yaml if missing and writes CA into config.yaml', () async {
      final configPath = '${tempDir.path}/config.yaml';
      final printed = <String>[];

      await runZoned(
        () => cert_cli.main(['generate', '--config', configPath]),
        zoneSpecification: ZoneSpecification(
          print: (_, _, _, line) => printed.add(line),
        ),
      );

      final configFile = fs.file(configPath);
      expect(configFile.existsSync(), isTrue);
      expect(
        printed.any((line) => line.contains('Created default config file')),
        isTrue,
      );

      final config = ServerConfig.loadOrCreate(configFile);
      expect(config.caCert, contains('BEGIN CERTIFICATE'));
      expect(config.caKey, contains('PRIVATE KEY'));
      expect(CertificateHelper.hasCa(configPath: configPath), isTrue);
    });

    test(
      'cert.dart install generates certificate first when not yet generated',
      () async {
        final configPath = '${tempDir.path}/config.yaml';
        CertificateAuthority? installedCa;
        File? installedFromFile;

        await runZoned(
          () => cert_cli.main(
            ['install', '--config', configPath],
            onInstall: (ca, file) async {
              installedCa = ca;
              installedFromFile = file;
            },
          ),
          zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
        );

        expect(installedCa, isNotNull);
        expect(installedFromFile?.path, equals(configPath));
        expect(CertificateHelper.hasCa(configPath: configPath), isTrue);

        final config = ServerConfig.loadOrCreate(fs.file(configPath));
        expect(config.caCert, equals(installedCa!.caCertPem));
        expect(config.caKey, equals(installedCa!.caKeyPem));
      },
    );

    test('cert.dart install reuses existing certificate in config.yaml when already generated', () async {
      final configPath = '${tempDir.path}/config.yaml';

      await runZoned(
        () => cert_cli.main(['generate', '--config', configPath]),
        zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
      );

      final generatedConfig = ServerConfig.loadOrCreate(fs.file(configPath));
      CertificateAuthority? installedCa;

      await cert_cli.main(
        ['install', '--config', configPath],
        onInstall: (ca, _) async {
          installedCa = ca;
        },
      );

      expect(installedCa, isNotNull);
      expect(installedCa!.caCertPem, equals(generatedConfig.caCert));
      expect(installedCa!.caKeyPem, equals(generatedConfig.caKey));
    });

    test('cert.dart generate accepts custom subject, key-size, and validity-days options', () async {
      final configPath = '${tempDir.path}/config.yaml';

      await runZoned(
        () => cert_cli.main([
          'generate',
          '--config',
          configPath,
          '--subject',
          '/CN=Custom Daxy CA/O=Custom Org/OU=Test/C=CA',
          '--key-size',
          '4096',
          '--validity-days',
          '30',
        ]),
        zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
      );

      final config = ServerConfig.loadOrCreate(fs.file(configPath));
      expect(config.caCert, isNotNull);

      final certPemFile = File('${tempDir.path}/check.pem')
        ..writeAsStringSync(config.caCert!);
      final textResult = Process.runSync('openssl', [
        'x509',
        '-in',
        certPemFile.path,
        '-noout',
        '-subject',
        '-text',
      ]);
      expect(textResult.exitCode, equals(0));
      final output = textResult.stdout.toString();
      expect(output, contains('Custom Daxy CA'));
      expect(output, contains('Custom Org'));
      expect(output, contains('4096 bit'));
    });

    test('cert.dart install utilizes custom subject, keySize, and validityDays when generating CA', () async {
      final configPath = '${tempDir.path}/config.yaml';
      CertificateAuthority? installedCa;

      await runZoned(
        () => cert_cli.main(
          [
            'install',
            '--config',
            configPath,
            '--subject',
            '/CN=Install Custom CA/O=Install Org/OU=Dev/C=GB',
            '--keySize',
            '2048',
            '--validityDays',
            '90',
          ],
          onInstall: (ca, _) async {
            installedCa = ca;
          },
        ),
        zoneSpecification: ZoneSpecification(print: (_, _, _, _) {}),
      );

      expect(installedCa, isNotNull);
      final certPemFile = File('${tempDir.path}/install_check.pem')
        ..writeAsStringSync(installedCa!.caCertPem);
      final textResult = Process.runSync('openssl', [
        'x509',
        '-in',
        certPemFile.path,
        '-noout',
        '-subject',
      ]);
      expect(textResult.exitCode, equals(0));
      final output = textResult.stdout.toString();
      expect(output, contains('Install Custom CA'));
      expect(output, contains('Install Org'));
    });

    test('parses ignore and record filter rules from YAML', () {
      final configFile = fs.file('${tempDir.path}/config.yaml')
        ..writeAsStringSync(
          'ignore:\n'
          '  - .*\\.png\$\n'
          '  - url: /health\n'
          '    method: GET\n'
          'record:\n'
          '  - ^http://localhost/api/.*\n'
          '  - url: /items\n'
          '    method: POST|PUT\n',
        );

      final config = ServerConfig.loadOrCreate(configFile);

      expect(config.ignore, hasLength(2));
      expect(
        config.ignore![0].matches(
          method: 'GET',
          url: 'http://example.com/logo.png',
        ),
        isTrue,
      );
      expect(
        config.ignore![1].matches(
          method: 'GET',
          url: 'http://example.com/health',
        ),
        isTrue,
      );
      expect(
        config.ignore![1].matches(
          method: 'POST',
          url: 'http://example.com/health',
        ),
        isFalse,
      );

      expect(config.record, hasLength(2));
      expect(
        config.record![0].matches(
          method: 'GET',
          url: 'http://localhost/api/users',
        ),
        isTrue,
      );
      expect(
        config.record![1].matches(
          method: 'post',
          url: 'http://localhost/items',
        ),
        isTrue,
      );
      expect(
        config.record![1].matches(
          method: 'GET',
          url: 'http://localhost/items',
        ),
        isFalse,
      );
    });
  });
}
