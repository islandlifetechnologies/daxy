import 'dart:io';
import 'dart:isolate';

import 'package:test/test.dart';

const _workerSource = r'''
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:daxy_http_proxy/daxy_http_proxy.dart';

Future<({List<String> established, List<int> listeningPorts})>
_inspectOpenTcpSockets() async {
  final result = await Process.run('lsof', [
    '-nP',
    '-a',
    '-p',
    '$pid',
    '-iTCP',
  ]);
  if (result.exitCode != 0 && (result.stdout as String).trim().isEmpty) {
    return (established: <String>[], listeningPorts: <int>[]);
  }

  final established = <String>[];
  final listeningPorts = <int>[];
  final lines = const LineSplitter().convert(result.stdout as String);
  for (final line in lines.skip(1)) {
    if (line.contains('(LISTEN)')) {
      final match = RegExp(r':(\d+)\s+\(LISTEN\)').firstMatch(line);
      if (match != null) {
        listeningPorts.add(int.parse(match.group(1)!));
      }
    } else if (line.contains('(ESTABLISHED)')) {
      established.add(line);
    }
  }
  return (established: established, listeningPorts: listeningPorts);
}

Future<void> main() async {
  final ca = CertificateAuthority.generate();

  final httpUpstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  httpUpstream.listen((req) async {
    req.response.statusCode = 200;
    req.response.write('ok-http');
    await req.response.close();
  });

  final httpsUpstream = await HttpServer.bindSecure(
    InternetAddress.loopbackIPv4,
    0,
    ca.securityContextForHost('127.0.0.1'),
  );
  httpsUpstream.listen((req) async {
    req.response.statusCode = 200;
    req.response.write('ok-https');
    await req.response.close();
  });

  final proxy = ProxyServer(
    ProxyServerConfig(
      address: InternetAddress.loopbackIPv4,
      ca: ca,
      port: 0,
    ),
  );
  await proxy.start();
  final proxyPort = proxy.port!;

  final expectedPorts = {httpUpstream.port, httpsUpstream.port, proxyPort};
  final baseline = await _inspectOpenTcpSockets();
  if (baseline.listeningPorts.toSet().length != expectedPorts.length ||
      !baseline.listeningPorts.toSet().containsAll(expectedPorts)) {
    stderr.writeln('Unexpected baseline listening ports: ${baseline.listeningPorts}');
    exitCode = 1;
    return;
  }

  const totalPerScheme = 200;
  for (var i = 0; i < totalPerScheme; i++) {
    final client = HttpClient()
      ..findProxy = ((_) => 'PROXY 127.0.0.1:$proxyPort')
      ..badCertificateCallback = (_, _, _) => true;
    try {
      final httpReq = await client.getUrl(
        Uri.parse('http://127.0.0.1:${httpUpstream.port}/$i'),
      );
      final httpResp = await httpReq.close();
      final httpBody = await utf8.decodeStream(httpResp);
      if (httpBody != 'ok-http') {
        throw StateError('Unexpected HTTP body: $httpBody');
      }

      final httpsReq = await client.getUrl(
        Uri.parse('https://127.0.0.1:${httpsUpstream.port}/$i'),
      );
      final httpsResp = await httpsReq.close();
      final httpsBody = await utf8.decodeStream(httpsResp);
      if (httpsBody != 'ok-https') {
        throw StateError('Unexpected HTTPS body: $httpsBody');
      }
    } finally {
      client.close(force: true);
    }
  }

  await Future<void>.delayed(const Duration(milliseconds: 200));

  final afterRequests = await _inspectOpenTcpSockets();
  final afterPorts = afterRequests.listeningPorts.toSet();
  if (afterPorts.length != expectedPorts.length ||
      !afterPorts.containsAll(expectedPorts)) {
    stderr.writeln(
      'Leaked listening ports after requests: '
      'expected=$expectedPorts actual=$afterPorts',
    );
    exitCode = 1;
    return;
  }
  if (afterRequests.established.isNotEmpty) {
    stderr.writeln(
      'Leaked ESTABLISHED sockets after requests: ${afterRequests.established}',
    );
    exitCode = 1;
    return;
  }

  await proxy.stop();
  await httpUpstream.close(force: true);
  await httpsUpstream.close(force: true);
  await Future<void>.delayed(const Duration(milliseconds: 50));

  final afterStop = await _inspectOpenTcpSockets();
  if (afterStop.listeningPorts.isNotEmpty || afterStop.established.isNotEmpty) {
    stderr.writeln(
      'Leaked sockets after stop: listening=${afterStop.listeningPorts}, '
      'established=${afterStop.established}',
    );
    exitCode = 1;
    return;
  }

  stdout.writeln('OK: $totalPerScheme HTTP + $totalPerScheme HTTPS requests clean');
}
''';

void main() {
  test('closes all client, upstream, and loopback sockets after hundreds of HTTP and HTTPS requests', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'daxy_socket_cleanup_',
    );
    addTearDown(() => tempDir.delete(recursive: true));

    final workerFile = File('${tempDir.path}/worker.dart');
    await workerFile.writeAsString(_workerSource);

    final packageConfig = Isolate.packageConfigSync;
    final result = await Process.run(Platform.resolvedExecutable, [
      if (packageConfig != null) '--packages=${packageConfig.toFilePath()}',
      workerFile.path,
    ]);

    expect(
      result.exitCode,
      0,
      reason: 'stdout: ${result.stdout}\nstderr: ${result.stderr}',
    );
    expect(result.stdout.toString(), contains('OK: 200 HTTP + 200 HTTPS'));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
