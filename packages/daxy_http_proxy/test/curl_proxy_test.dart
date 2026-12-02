@TestOn('mac-os || linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

/// End-to-end test that drives the proxy with the real `curl` binary.
///
/// curl is configured to:
/// - route traffic through the proxy (`--proxy`),
/// - trust the proxy's generated CA (`--cacert`) so the MITM leaf cert is
///   accepted without `--insecure`,
/// - request a compressed response (`--compressed`), so the upstream replies
///   with `Content-Encoding: gzip` / `br` / `deflate`.
///
/// An interceptor captures the response body as seen by the proxy so we can
/// verify that the proxy decoded the contents (i.e. interceptors receive the
/// plain-text body, not compressed bytes).
void main() {
  const targetUrl =
      'https://currentmillis.com/time/minutes-since-unix-epoch.php';

  Logger.root.level = Level.FINE;
  Logger.root.onRecord.listen(
    (r) => stderr.writeln(
      '  [${r.level.name.padRight(7)}] ${r.loggerName}: ${r.message}'
      '${r.error == null ? '' : '\n    ${r.error}'}',
    ),
  );

  late Directory tempDir;
  late File caFile;
  late ProxyServer proxy;
  late _CapturingInterceptor capture;

  setUpAll(() async {
    final ca = CertificateAuthority.generate();
    tempDir = Directory.systemTemp.createTempSync('dart_proxy_curl_test_');
    caFile = File('${tempDir.path}${Platform.pathSeparator}ca.pem')
      ..writeAsStringSync('${ca.caCertPem}\n');

    capture = _CapturingInterceptor();
    proxy = ProxyServer(
      ProxyServerConfig(ca: ca, interceptors: [capture], port: 0),
    );
    await proxy.start();
  });

  tearDownAll(() async {
    await proxy.stop();
    try {
      tempDir.deleteSync(recursive: true);
    } catch (_) {}
  });

  setUp(() => capture.clear());

  Future<ProcessResult> runCurl(List<String> extraArgs) {
    final args = [
      '--silent',
      '--show-error',
      '--fail',
      '--max-time',
      '30',
      '--proxy',
      'http://${proxy.address!.host}:${proxy.port}',
      '--cacert',
      caFile.path,
      '--write-out',
      r'\n%{http_code}',
      ...extraArgs,
      targetUrl,
    ];
    stderr.writeln('  \$ curl ${args.join(' ')}');
    return Process.run('curl', args, stdoutEncoding: utf8);
  }

  void verify(ProcessResult result) {
    stderr
      ..writeln('  curl exit code: ${result.exitCode}')
      ..writeln('  curl stdout: ${result.stdout}')
      ..writeln('  curl stderr: ${result.stderr}');

    expect(result.exitCode, 0, reason: 'curl failed: ${result.stderr}');

    final out = (result.stdout as String).trimRight();
    final nl = out.lastIndexOf('\n');
    final body = out.substring(0, nl).trim();
    final status = out.substring(nl + 1).trim();
    expect(status, '200');

    // Body delivered to curl must be the minutes since the epoch.
    final nowMin = Duration(
      milliseconds: DateTime.now().millisecondsSinceEpoch,
    ).inMinutes;
    final minutes = int.tryParse(body);
    expect(minutes, isNotNull, reason: 'Unexpected body from curl: $body');
    expect((nowMin - minutes!).abs(), lessThanOrEqualTo(5));

    // The proxy itself must have seen the decoded (plain-text) body.
    expect(capture.urls, contains(Uri.parse(targetUrl)));
    expect(capture.statuses, contains(200));
    final proxyBody = capture.bodies.last;
    final decoded = utf8.decode(proxyBody, allowMalformed: true).trim();
    expect(
      int.tryParse(decoded),
      isNotNull,
      reason:
          'Proxy did not decode response contents. '
          'Raw bytes (first 32): ${proxyBody.take(32).toList()}',
    );
    expect(int.parse(decoded), minutes);
  }

  test(
    'curl through proxy (identity encoding) returns 200',
    () async => verify(await runCurl(const [])),
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test(
    'curl --compressed through proxy returns 200 and proxy decodes body',
    () async => verify(await runCurl(const ['--compressed'])),
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test(
    'curl with explicit gzip Accept-Encoding through proxy returns 200',
    () async => verify(
      await runCurl(const ['--compressed', '-H', 'Accept-Encoding: gzip']),
    ),
    timeout: const Timeout(Duration(seconds: 60)),
  );

  // currentmillis.com (Cloudflare) only compresses this endpoint when the
  // client offers Brotli. dart:io cannot decode Brotli, so the proxy must
  // restrict the upstream Accept-Encoding to encodings it can decode;
  // otherwise interceptors would see opaque `br` bytes.
  test(
    'curl offering only br through proxy returns 200 with decoded body',
    () async => verify(
      await runCurl(const ['--compressed', '-H', 'Accept-Encoding: br']),
    ),
    timeout: const Timeout(Duration(seconds: 60)),
  );

  // Deterministically exercise the decode path with an upstream that always
  // gzips its response (the public URL may not compress small bodies).
  test('proxy decodes a gzip-encoded upstream body (local upstream)', () async {
    const payload = 'minutes=29880864';
    final upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..autoCompress = false;
    upstream.listen((req) {
      final gz = gzip.encode(utf8.encode(payload));
      req.response
        ..headers.set(HttpHeaders.contentTypeHeader, 'text/plain')
        ..headers.set(HttpHeaders.contentEncodingHeader, 'gzip')
        ..headers.contentLength = gz.length
        ..add(gz)
        ..close();
    });

    try {
      final url = 'http://127.0.0.1:${upstream.port}/gz';
      final result = await Process.run('curl', [
        '--silent',
        '--show-error',
        '--fail',
        '--max-time',
        '30',
        '--noproxy',
        '',
        '--proxy',
        'http://${proxy.address!.host}:${proxy.port}',
        '--compressed',
        url,
      ]);
      stderr.writeln('  curl stdout: ${result.stdout}');
      expect(result.exitCode, 0, reason: 'curl failed: ${result.stderr}');
      expect(result.stdout, payload);

      expect(capture.bodies, isNotEmpty);
      expect(utf8.decode(capture.bodies.last), payload);
      expect(
        capture.contentEncodings.last,
        isNull,
        reason: 'Content-Encoding should be removed after decoding',
      );
    } finally {
      await upstream.close(force: true);
    }
  }, timeout: const Timeout(Duration(seconds: 60)));
}

class _CapturingInterceptor() extends ProxyInterceptor {
  final List<List<int>> bodies = [];
  final List<String?> contentEncodings = [];
  final List<int> statuses = [];
  final List<Uri> urls = [];

  void clear() {
    urls.clear();
    statuses.clear();
    bodies.clear();
    contentEncodings.clear();
  }

  @override
  Future<ProxyResponse> onResponse(
    ProxyRequest request,
    ProxyResponse response,
  ) async {
    urls.add(request.url);
    statuses.add(response.statusCode);
    bodies.add(List<int>.of(response.body));
    contentEncodings.add(
      response.headers.value(HttpHeaders.contentEncodingHeader),
    );
    return response;
  }
}
