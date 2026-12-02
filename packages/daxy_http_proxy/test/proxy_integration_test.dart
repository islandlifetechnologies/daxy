import 'dart:convert';
import 'dart:io';

import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';

void main() {
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen(
    (r) => stderr.writeln(
      '  [${r.level.name.padRight(7)}] ${r.loggerName}: ${r.message}',
    ),
  );

  group('Proxy integration — example.com', () {
    late CertificateAuthority ca;
    late ProxyServer proxy;

    /// Interceptor that records every URL seen.
    late _RecordingInterceptor recorder;

    setUpAll(() async {
      // Generate a fresh CA and start the proxy on a random port.
      ca = CertificateAuthority.generate();
      recorder = _RecordingInterceptor();
      proxy = ProxyServer(
        ProxyServerConfig(
          ca: ca, // OS assigns a free port
          interceptors: [recorder],
          port: 0,
        ),
      );
      await proxy.start();
      stderr.writeln('Proxy listening on ${proxy.address!.host}:${proxy.port}');
    });

    tearDownAll(() async {
      await proxy.stop();
    });

    setUp(() => recorder.clear());

    // -------------------------------------------------------------------------
    // Helper: build an http.Client whose underlying dart:io HttpClient routes
    // traffic through the proxy and trusts our custom CA cert.
    // -------------------------------------------------------------------------
    http.Client buildProxyClient() {
      final ioClient = HttpClient(context: _buildSecurityContext(ca.caCertPem))
        ..findProxy = (uri) {
          return 'PROXY ${proxy.address!.host}:${proxy.port!}; DIRECT';
        }
        ..badCertificateCallback = (cert, host, port) {
          // Accept certs signed by our CA (already in the security context)
          // and log anything else instead of hard-failing.
          stderr.writeln(
            '  Bad cert for $host:$port — subject: ${cert.subject}',
          );
          return true;
        };

      ioClient;
      return IOClient(ioClient);
    }

    // -------------------------------------------------------------------------
    // Tests
    // -------------------------------------------------------------------------

    test('plain HTTP GET http://example.com returns 200', () async {
      final client = buildProxyClient();
      try {
        final response = await client
            .get(Uri.parse('http://example.com/'))
            .timeout(const Duration(seconds: 30));

        expect(response.statusCode, equals(200));
        expect(response.body, contains('Example Domain'));
        expect(
          recorder.requestUrls,
          contains(Uri.parse('http://example.com/')),
        );
      } finally {
        client.close();
      }
    }, timeout: const Timeout(Duration(seconds: 60)));

    test(
      'HTTPS GET https://currentmillis.com/time/minutes-since-unix-epoch.php returns 200 (MITM)',
      () async {
        final client = buildProxyClient();
        try {
          final response = await client
              .get(
                Uri.parse(
                  'https://currentmillis.com/time/minutes-since-unix-epoch.php',
                ),
              )
              .timeout(const Duration(seconds: 30));

          expect(response.statusCode, equals(200));
          final nowMin = Duration(
            milliseconds: DateTime.now().millisecondsSinceEpoch,
          ).inMinutes;
          final minutes = int.parse(response.body);
          expect((nowMin - minutes).abs(), lessThanOrEqualTo(5));
          // Confirm the interceptor actually saw the HTTPS request.
          expect(
            recorder.requestUrls.map((u) => u.host),
            contains('currentmillis.com'),
          );
        } finally {
          client.close();
        }
      },
      timeout: const Timeout(Duration(seconds: 60)),
    );

    test('interceptor receives both request and response', () async {
      final client = buildProxyClient();
      try {
        await client
            .get(Uri.parse('http://example.com/'))
            .timeout(const Duration(seconds: 30));

        expect(recorder.requestUrls, isNotEmpty);
        expect(recorder.responseStatuses, isNotEmpty);
        expect(recorder.responseStatuses.first, equals(200));
      } finally {
        client.close();
      }
    }, timeout: const Timeout(Duration(seconds: 60)));

    test('interceptor can rewrite response body', () async {
      final rewritingProxy = ProxyServer(
        ProxyServerConfig(
          ca: ca,
          interceptors: [_BodyRewritingInterceptor('REWRITTEN')],
          port: 0,
        ),
      );
      await rewritingProxy.start();

      final ioClient = HttpClient(context: _buildSecurityContext(ca.caCertPem))
        ..findProxy = (uri) =>
            'PROXY ${rewritingProxy.address!.host}:${rewritingProxy.port!}; DIRECT';
      final client = IOClient(ioClient);

      try {
        final response = await client
            .get(Uri.parse('http://example.com/'))
            .timeout(const Duration(seconds: 30));

        expect(response.body, equals('REWRITTEN'));
      } finally {
        client.close();
        await rewritingProxy.stop();
      }
    }, timeout: const Timeout(Duration(seconds: 60)));
  });
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

/// Builds a [SecurityContext] that trusts the given [caCertPem] in addition
/// to the default system roots, so HTTPS responses using our proxy CA are
/// accepted by the `http` package client.
SecurityContext _buildSecurityContext(String caCertPem) {
  final ctx = SecurityContext(withTrustedRoots: true);
  ctx.setTrustedCertificatesBytes(latin1.encode(caCertPem));
  return ctx;
}

// ---------------------------------------------------------------------------
// Test interceptors
// ---------------------------------------------------------------------------

class _RecordingInterceptor() extends ProxyInterceptor {
  final List<Uri> requestUrls = [];
  final List<int> responseStatuses = [];

  void clear() {
    requestUrls.clear();
    responseStatuses.clear();
  }

  @override
  Future<ProxyRequest> onRequest(ProxyRequest request) async {
    requestUrls.add(request.url);
    return request;
  }

  @override
  Future<ProxyResponse> onResponse(
    ProxyRequest request,
    ProxyResponse response,
  ) async {
    responseStatuses.add(response.statusCode);
    return response;
  }
}

class const _BodyRewritingInterceptor(
  final String replacement,
) extends ProxyInterceptor {
  @override
  Future<ProxyResponse> onResponse(
    ProxyRequest request,
    ProxyResponse response,
  ) async {
    return _RewrittenProxyResponse(
      body: utf8.encode(replacement),
      headers: response.headers,
      statusCode: response.statusCode,
    );
  }
}

class const _RewrittenProxyResponse({
  @override required final List<int> body,
  @override required final HttpHeaders headers,
  @override required final int statusCode,
}) implements ProxyResponse;
