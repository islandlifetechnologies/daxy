import 'package:clock/clock.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:test/test.dart';

void main() {
  group('InterceptorCondition', () {
    test('empty() creates invalid condition with generated id', () {
      final condition = InterceptorCondition.empty();

      expect(condition.id, isNotEmpty);
      expect(condition.contextPath, isEmpty);
      expect(condition.criteria, isEmpty);
      expect(condition.valid, isFalse);
    });

    test('valid is true only when contextPath and criteria are non-empty', () {
      expect(
        InterceptorCondition(contextPath: 'method', criteria: '').valid,
        isFalse,
      );
      expect(
        InterceptorCondition(contextPath: '', criteria: 'GET').valid,
        isFalse,
      );
      expect(
        InterceptorCondition(contextPath: 'method', criteria: 'GET').valid,
        isTrue,
      );
    });

    test('copyWith and JSON round-trip', () {
      final original = InterceptorCondition(
        contextPath: 'method',
        criteria: 'POST',
        id: 'cond-1',
      );
      final copied = original.copyWith(criteria: 'PUT');
      expect(copied.id, 'cond-1');
      expect(copied.contextPath, 'method');
      expect(copied.criteria, 'PUT');

      final decoded = InterceptorCondition.fromJson(copied.toJson());
      expect(decoded.id, copied.id);
      expect(decoded.contextPath, copied.contextPath);
      expect(decoded.criteria, copied.criteria);
    });
  });

  group('InterceptorResponder', () {
    test('defaults delay to Duration.zero and round-trips JSON', () {
      final responder = InterceptorResponder(
        context: {'status': 200},
        respondTo: ProxyOnType.response,
      );

      expect(responder.delay, Duration.zero);
      expect(responder.id, isNotEmpty);

      final updated = responder.copyWith(
        delay: const Duration(milliseconds: 250),
        respondTo: ProxyOnType.request,
      );
      expect(updated.delay, const Duration(milliseconds: 250));
      expect(updated.respondTo, ProxyOnType.request);

      final decoded = InterceptorResponder.fromJson(updated.toJson());
      expect(decoded.id, updated.id);
      expect(decoded.context, updated.context);
      expect(decoded.delay, updated.delay);
      expect(decoded.respondTo, updated.respondTo);
    });
  });

  group('InterceptorContext', () {
    test('asContext flattens request, response, vars, and templateContext', () {
      final request = DaxyProxyEntry(
        context: {'body': '{"user":"alice"}'},
        method: 'POST',
        plugin: 'http',
        uri: Uri.parse('https://example.com/login'),
      );
      final response = DaxyProxyEntry(
        context: {'body': '{"token":"xyz"}', 'status': 200},
        method: 'POST',
        plugin: 'http',
        uri: Uri.parse('https://example.com/login'),
      );

      final ctx = InterceptorContext(
        request: request,
        response: response,
        templateContext: {'custom': 42, 'uri': 'overwritten'},
        vars: {'env': 'prod'},
      ).asContext();

      expect(ctx['custom'], 42);
      expect(ctx['method'], 'POST');
      expect(ctx['uri'], 'https://example.com/login');
      expect(ctx['request'], request.fullContext);
      expect(ctx['requestBody'], {'user': 'alice'});
      expect(ctx['response'], response.fullContext);
      expect(ctx['responseBody'], {'token': 'xyz'});
      expect(ctx['vars'], {'env': 'prod'});
    });

    test('asContext handles null response', () {
      final request = DaxyProxyEntry(
        context: {},
        method: 'GET',
        plugin: 'http',
        uri: Uri.parse('https://example.com/ping'),
      );

      final ctx = InterceptorContext(
        request: request,
        response: null,
        templateContext: const {},
        vars: const {},
      ).asContext();

      expect(ctx['response'], isNull);
      expect(ctx['responseBody'], isNull);
    });
  });

  group('ProxyOnType', () {
    test('lookup resolves case-insensitively and falls back to defaultsTo', () {
      expect(ProxyOnType.lookup('request'), ProxyOnType.request);
      expect(ProxyOnType.lookup('RESPONSE'), ProxyOnType.response);
      expect(ProxyOnType.lookup(null), ProxyOnType.request);
      expect(
        ProxyOnType.lookup('unknown', defaultsTo: ProxyOnType.response),
        ProxyOnType.response,
      );
      expect(ProxyOnType.request.display, 'Request');
      expect(ProxyOnType.response.display, 'Response');
    });
  });

  group('ProxyInterceptor', () {
    test('empty() provides permissive defaults', () {
      final fixedTime = DateTime.utc(2026, 1, 1);
      final interceptor = withClock(
        Clock.fixed(fixedTime),
        ProxyInterceptor.empty,
      );

      expect(interceptor.enabled, isTrue);
      expect(interceptor.on, ProxyOnType.request);
      expect(interceptor.plugin, '.*');
      expect(interceptor.uri, '.*');
      expect(interceptor.conditions, isEmpty);
      expect(interceptor.variables, isEmpty);
      expect(interceptor.timestamp, fixedTime);
    });

    test('display and toString use interceptorName or fall back to uri', () {
      final unnamed = ProxyInterceptor(
        conditions: [],
        plugin: 'http',
        responder: InterceptorResponder(
          context: const {},
          respondTo: ProxyOnType.request,
        ),
        uri: 'https://example.com',
        variables: {},
      );
      expect(unnamed.display, '[http]: https://example.com');
      expect(unnamed.toString(), '[http]: https://example.com');

      final named = unnamed.copyWith(interceptorName: 'My Rule');
      expect(named.display, '[http]: My Rule');
      expect(named.toString(), '[http]: My Rule');
    });

    test('compareTo orders by plugin, interceptorName, then uri', () {
      ProxyInterceptor make({
        String? name,
        required String plugin,
        required String uri,
      }) => ProxyInterceptor(
        conditions: [],
        interceptorName: name,
        plugin: plugin,
        responder: InterceptorResponder(
          context: const {},
          respondTo: ProxyOnType.request,
        ),
        uri: uri,
        variables: {},
      );

      final a = make(name: 'Alpha', plugin: 'grpc', uri: 'b');
      final b = make(name: 'alpha', plugin: 'http', uri: 'b');
      final c = make(name: 'Beta', plugin: 'http', uri: 'a');
      final d = make(name: null, plugin: 'http', uri: 'a');
      final e = make(name: null, plugin: 'http', uri: 'z');

      final list = [e, c, d, b, a]..sort();
      expect(list, [a, b, c, d, e]);
    });

    test('toJson and fromJson round-trip', () {
      final original = ProxyInterceptor(
        conditions: [
          InterceptorCondition(contextPath: 'method', criteria: 'GET'),
        ],
        description: 'Mocks GET',
        enabled: false,
        id: 'inter-1',
        interceptorName: 'Mock',
        on: ProxyOnType.response,
        plugin: 'http',
        responder: InterceptorResponder(
          context: {'status': 200},
          delay: const Duration(milliseconds: 50),
          id: 'resp-1',
          respondTo: ProxyOnType.response,
        ),
        timestamp: DateTime.utc(2026, 3, 4),
        uri: 'https://example.com/.*',
        variables: {'token': 'abc'},
      );

      final decoded = ProxyInterceptor.fromJson(original.toJson());
      expect(decoded.id, original.id);
      expect(decoded.description, original.description);
      expect(decoded.enabled, isFalse);
      expect(decoded.interceptorName, 'Mock');
      expect(decoded.on, ProxyOnType.response);
      expect(decoded.plugin, 'http');
      expect(decoded.uri, original.uri);
      expect(decoded.variables, {'token': 'abc'});
      expect(decoded.conditions, hasLength(1));
      expect(decoded.responder.delay, const Duration(milliseconds: 50));
    });
  });
}
