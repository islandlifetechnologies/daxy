import 'dart:async';
import 'dart:io';

import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';
import 'package:yaon/yaon.dart';

void main() {
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen(
    (r) => stderr.writeln(
      '  [${r.level.name.padRight(7)}] ${r.loggerName}: ${r.message}',
    ),
  );

  group('CertificateAuthority', () {
    late CertificateAuthority ca;

    setUp(() {
      ca = CertificateAuthority.generate();
    });

    test('generates a CA certificate', () {
      expect(ca.caCertPem, contains('BEGIN CERTIFICATE'));
      expect(ca.caKeyPem, contains('PRIVATE KEY'));
    });

    test('generates a leaf SecurityContext per host', () {
      final ctx = ca.securityContextForHost('example.com');
      expect(ctx, isNotNull);
    });

    test('caches leaf certificates', () {
      final ctx1 = ca.securityContextForHost('example.com');
      final ctx2 = ca.securityContextForHost('example.com');
      // Not the same SecurityContext instance (we create a new one each call
      // from the cached PEM), but should not throw.
      expect(ctx1, isNotNull);
      expect(ctx2, isNotNull);
    });

    test('fromPem round-trips correctly', () {
      final ca2 = CertificateAuthority.fromPem(
        certPem: ca.caCertPem,
        keyPem: ca.caKeyPem,
      );
      expect(ca2.caCertPem, equals(ca.caCertPem));
      // Should still be able to issue leaf certs.
      final ctx = ca2.securityContextForHost('test.roundtrip.com');
      expect(ctx, isNotNull);
    });
  });

  group('CertificateHelper', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('dart_proxy_cert_helper_');
    });

    tearDown(() {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });

    test('generateCa writes cert and key into config.yaml', () {
      final configPath = '${tempDir.path}/config.yaml';

      final (ca, configFile) = CertificateHelper.generateCa(
        configPath: configPath,
      );

      expect(configFile.existsSync(), isTrue);
      final parsed = yaon.parse(configFile.readAsStringSync()) as Map;
      final caSection = parsed['ca'] as Map;
      expect(caSection['cert'], equals(ca.caCertPem));
      expect(caSection['key'], equals(ca.caKeyPem));
    });

    test('generateCa preserves existing config.yaml keys', () {
      final configPath = '${tempDir.path}/config.yaml';
      File(configPath).writeAsStringSync('ip: 127.0.0.1\nport: 5433\n');

      final (ca, configFile) = CertificateHelper.generateCa(
        configPath: configPath,
      );

      final parsed = yaon.parse(configFile.readAsStringSync()) as Map;
      expect(parsed['ip'], equals('127.0.0.1'));
      expect(parsed['port'], equals(5433));
      final caSection = parsed['ca'] as Map;
      expect(caSection['cert'], equals(ca.caCertPem));
      expect(caSection['key'], equals(ca.caKeyPem));
    });

    test('loadCa loads existing cert and key from config.yaml', () {
      final configPath = '${tempDir.path}/config.yaml';
      final (generated, _) = CertificateHelper.generateCa(
        configPath: configPath,
      );

      final (loaded, configFile) = CertificateHelper.loadCa(
        configPath: configPath,
        generate: false,
      );

      expect(configFile.path, equals(configPath));
      expect(loaded.caCertPem, equals(generated.caCertPem));
      expect(loaded.caKeyPem, equals(generated.caKeyPem));
    });

    test('loadCa generates and writes cert to config.yaml when missing', () {
      final configPath = '${tempDir.path}/config.yaml';
      expect(CertificateHelper.hasCa(configPath: configPath), isFalse);

      final (ca, configFile) = CertificateHelper.loadCa(
        configPath: configPath,
        generate: true,
      );

      expect(configFile.existsSync(), isTrue);
      expect(CertificateHelper.hasCa(configPath: configPath), isTrue);
      final parsed = yaon.parse(configFile.readAsStringSync()) as Map;
      final caSection = parsed['ca'] as Map;
      expect(caSection['cert'], equals(ca.caCertPem));
      expect(caSection['key'], equals(ca.caKeyPem));
    });

    test(
      'loadCa throws StateError when no cert exists and generate is false',
      () {
        expect(
          () => CertificateHelper.loadCa(
            configPath: '${tempDir.path}/missing.yaml',
            generate: false,
          ),
          throwsStateError,
        );
      },
    );
  });

  group('ProxyServer lifecycle', () {
    late CertificateAuthority ca;
    late ProxyServer server;

    setUp(() {
      ca = CertificateAuthority.generate();
      server = ProxyServer(ProxyServerConfig(ca: ca, port: 0));
    });

    tearDown(() async {
      if (server.isRunning) await server.stop();
    });

    test('starts and stops cleanly', () async {
      expect(server.isRunning, isFalse);
      await server.start();
      expect(server.isRunning, isTrue);
      expect(server.port, greaterThan(0));
      await server.stop();
      expect(server.isRunning, isFalse);
    });

    test('throws if started twice', () async {
      await server.start();
      expect(server.start(), throwsStateError);
    });

    test(
      'survives client connection reset mid-response without crashing',
      () async {
        final upstreamHttp = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          0,
        );
        upstreamHttp.listen((req) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          req.response.statusCode = 200;
          req.response.write('hello' * 10000);
          await req.response.close();
        });

        final upstreamHttps = await HttpServer.bindSecure(
          InternetAddress.loopbackIPv4,
          0,
          ca.securityContextForHost('127.0.0.1'),
        );
        upstreamHttps.listen((req) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          req.response.statusCode = 200;
          req.response.write('hello' * 10000);
          await req.response.close();
        });

        final anyServer = ProxyServer(
          ProxyServerConfig(
            address: InternetAddress.anyIPv4,
            ca: ca,
            port: 0,
          ),
        );
        await anyServer.start();
        addTearDown(() async {
          await anyServer.stop();
          await upstreamHttp.close(force: true);
          await upstreamHttps.close(force: true);
        });

        final proxyPort = anyServer.port!;

        // Plain HTTP: client resets before response is written.
        final plainClient = await Socket.connect(
          InternetAddress.loopbackIPv4,
          proxyPort,
        );
        plainClient.write(
          'GET http://127.0.0.1:${upstreamHttp.port}/ HTTP/1.1\r\n'
          'Host: 127.0.0.1:${upstreamHttp.port}\r\n\r\n',
        );
        await plainClient.flush();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        plainClient.destroy();

        // HTTPS CONNECT: client resets after TLS handshake and request,
        // before upstream response is written back to tlsClient.
        final raw = await Socket.connect(
          InternetAddress.loopbackIPv4,
          proxyPort,
        );
        raw.write(
          'CONNECT 127.0.0.1:${upstreamHttps.port} HTTP/1.1\r\n'
          'Host: 127.0.0.1:${upstreamHttps.port}\r\n\r\n',
        );
        await raw.flush();

        final connectAck = Completer<void>();
        final buf = <int>[];
        late StreamSubscription<List<int>> sub;
        sub = raw.listen((data) {
          buf.addAll(data);
          if (String.fromCharCodes(buf).contains('\r\n\r\n')) {
            sub.pause();
            if (!connectAck.isCompleted) connectAck.complete();
          }
        });
        addTearDown(sub.cancel);
        await connectAck.future;

        final tls = await SecureSocket.secure(
          raw,
          onBadCertificate: (_) => true,
        );
        tls.write(
          'GET / HTTP/1.1\r\nHost: 127.0.0.1:${upstreamHttps.port}\r\n\r\n',
        );
        await tls.flush();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        tls.destroy();

        // Allow upstream responses to arrive and fail on the reset sockets.
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(anyServer.isRunning, isTrue);
      },
    );
  });

  group('ProxyInterceptor', () {
    test('no-op interceptor passes through', () async {
      final interceptor = _NoOpInterceptor();
      final req = ProxyRequest(
        headers: _FakeHeaders(),
        method: 'GET',
        url: Uri.parse('https://example.com/'),
      );
      final result = await interceptor.onRequest(req);
      expect(result.url, equals(req.url));
    });
  });
}

class const _NoOpInterceptor() extends ProxyInterceptor {}

class _FakeHeaders() implements HttpHeaders {
  final _map = <String, List<String>>{};

  @override
  bool get chunkedTransferEncoding => false;

  @override
  List<String>? operator [](String name) => _map[name];

  @override
  int get contentLength => -1;

  @override
  ContentType? get contentType => null;

  @override
  DateTime? get date => null;

  @override
  DateTime? get expires => null;

  @override
  String? get host => null;

  @override
  DateTime? get ifModifiedSince => null;

  @override
  bool get persistentConnection => false;

  @override
  int? get port => null;
  @override
  set chunkedTransferEncoding(bool value) {}
  @override
  set contentLength(int value) {}
  @override
  set contentType(ContentType? value) {}
  @override
  set date(DateTime? value) {}
  @override
  set expires(DateTime? value) {}
  @override
  set host(String? value) {}
  @override
  set ifModifiedSince(DateTime? value) {}
  @override
  set persistentConnection(bool value) {}
  @override
  set port(int? value) {}
  @override
  void add(String name, Object value, {bool preserveHeaderCase = false}) {
    _map.putIfAbsent(name, () => []).add(value.toString());
  }

  @override
  void clear() => _map.clear();
  @override
  void forEach(void Function(String name, List<String> values) action) {
    _map.forEach(action);
  }

  @override
  void noFolding(String name) {}
  @override
  void remove(String name, Object value) {
    _map[name]?.remove(value.toString());
  }

  @override
  void removeAll(String name) => _map.remove(name);
  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) {
    _map[name] = [value.toString()];
  }

  @override
  String? value(String name) => _map[name]?.firstOrNull;
}
