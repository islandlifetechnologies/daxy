import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_http_proxy/daxy_http_proxy.dart' as http_proxy;
import 'package:daxy_server/daxy_server.dart';
import 'package:file/file.dart';
import 'package:io_ext/io_ext.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';

void main() {
  late http_proxy.CertificateAuthority ca;

  setUpAll(() {
    ca = http_proxy.CertificateAuthority.generate();
  });

  group('DaxyServer HTTP Proxy Integration', () {
    late Directory tempDir;
    late InterceptorRepository interceptorRepo;
    late VariableRepository variableRepo;
    late DaxyServer daxyServer;
    late HttpServer wsServer;
    late HttpServer upstream;
    late int upstreamHits;
    late String? lastUpstreamHeader;
    late String? lastUpstreamBody;

    setUp(() async {
      tempDir = await fs.systemTempDirectory.createTemp('daxy_server_test_');
      interceptorRepo = InterceptorRepository(
        templateContext: DefaultTemplateContext(),
      );
      variableRepo = VariableRepository();

      daxyServer = DaxyServer(
        intersceptorFactory: () => interceptorRepo,
        loggingService: LoggingService(level: Level.OFF),
        persistenceFactory: ({required PersistenceChanged onChanged}) =>
            PersistenceRepository(onChanged: onChanged, root: tempDir),
        variableFactory: () => variableRepo,
      );

      wsServer = await daxyServer.serve(
        address: InternetAddress.loopbackIPv4,
        ca: ca,
        port: 0,
        proxyPort: 0,
      );

      upstreamHits = 0;
      lastUpstreamHeader = null;
      lastUpstreamBody = null;

      upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      upstream.listen((req) async {
        upstreamHits++;
        lastUpstreamHeader = req.headers.value('x-custom-req');
        final reqBytes = await req.fold<List<int>>(
          <int>[],
          (acc, chunk) => acc..addAll(chunk),
        );
        lastUpstreamBody = reqBytes.isEmpty ? null : utf8.decode(reqBytes);

        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        req.response.headers.set('x-upstream', 'original');
        req.response.write(
          json.encode({
            'path': req.uri.path,
            'method': req.method,
            'echoHeader': lastUpstreamHeader,
            'echoBody': lastUpstreamBody,
          }),
        );
        await req.response.close();
      });
    });

    tearDown(() async {
      daxyServer.dispose();
      await upstream.close(force: true);
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    Future<({int statusCode, HttpHeaders headers, String body})>
    sendProxiedRequest({
      String? body,
      Map<String, String>? headers,
      String method = 'GET',
      required String path,
    }) async {
      final proxyPort = daxyServer.proxyServer!.port!;
      final client = HttpClient()
        ..findProxy = ((_) => 'PROXY localhost:$proxyPort');

      try {
        final uri = Uri.parse('http://localhost:${upstream.port}$path');
        final request = await client.openUrl(method, uri);
        headers?.forEach(request.headers.set);
        if (body != null) {
          final bytes = utf8.encode(body);
          request.contentLength = bytes.length;
          request.add(bytes);
        }
        final response = await request.close();
        final responseBody = await utf8.decodeStream(response);
        return (
          statusCode: response.statusCode,
          headers: response.headers,
          body: responseBody,
        );
      } finally {
        client.close(force: true);
      }
    }

    Future<
      ({
        Peer peer,
        List<DaxyProxyEntry> requests,
        List<DaxyProxyEntry> responses,
        List<InterceptedParams> intercepted,
        List<TransientVariablesParams> transientVars,
      })
    >
    connectClient({
      String name = 'test-gui',
      AttachType type = AttachType.gui,
    }) async {
      final channel = IOWebSocketChannel.connect(
        'ws://localhost:${wsServer.port}',
      );
      final peer = Peer(channel.cast<String>());
      final requests = <DaxyProxyEntry>[];
      final responses = <DaxyProxyEntry>[];
      final intercepted = <InterceptedParams>[];
      final transientVars = <TransientVariablesParams>[];

      RpcNotification.onRequest.listen(peer, requests.add);
      RpcNotification.onResponse.listen(peer, responses.add);
      RpcNotification.intercepted.listen(peer, intercepted.add);
      RpcNotification.onTransientVariablesChanged.listen(
        peer,
        transientVars.add,
      );
      RpcNotification.onPersistenceChanged.listen(peer, (_) {});

      unawaited(peer.listen());

      await RpcMethod.attach.send(peer, AttachParams(name: name, type: type));

      return (
        peer: peer,
        requests: requests,
        responses: responses,
        intercepted: intercepted,
        transientVars: transientVars,
      );
    }

    Future<
      ({
        Peer peer,
        List<DaxyProxyEntry> requests,
        List<DaxyProxyEntry> responses,
        List<InterceptedParams> intercepted,
        List<TransientVariablesParams> transientVars,
      })
    >
    connectGui() => connectClient();

    test(
      'forwards unmatched HTTP request to upstream and notifies GUI',
      () async {
        final gui = await connectGui();

        final result = await sendProxiedRequest(path: '/hello');

        expect(result.statusCode, equals(200));
        expect(upstreamHits, equals(1));
        final decoded = json.decode(result.body) as Map<String, dynamic>;
        expect(decoded['path'], equals('/hello'));
        expect(decoded['method'], equals('GET'));

        // Give async GUI notifications a brief moment to arrive.
        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(gui.requests, hasLength(1));
        expect(gui.requests.first.uri.path, equals('/hello'));
        expect(gui.responses, hasLength(1));
        expect(gui.responses.first.id, equals(gui.requests.first.id));
        expect(gui.responses.first.context['status'], equals(200));
        expect(gui.intercepted, isEmpty);

        await gui.peer.close();
      },
    );

    test('short-circuits HTTP request when request interceptor responds with response', () async {
      final gui = await connectGui();

      final interceptor = ProxyInterceptor(
        conditions: [
          InterceptorCondition(contextPath: 'method', criteria: 'GET'),
        ],
        enabled: true,
        id: 'short-circuit-1',
        interceptorName: 'Short Circuit Mock',
        on: ProxyOnType.request,
        plugin: 'http',
        responder: InterceptorResponder(
          context: {
            'status': 201,
            'headers': {
              'content-type': 'application/json',
              'x-mocked': 'true',
              // Include gzip content-encoding to verify the proxy strips it
              // since interceptor bodies are stored uncompressed.
              'content-encoding': 'gzip',
            },
            'body': json.encode({'mocked': true, 'message': 'from daxy'}),
          },
          respondTo: ProxyOnType.response,
        ),
        uri: 'http://localhost:${upstream.port}/mocked',
        variables: {},
      );
      interceptorRepo.interceptors[interceptor.id] = interceptor;

      final result = await sendProxiedRequest(path: '/mocked');

      expect(result.statusCode, equals(201));
      expect(result.headers.value('x-mocked'), equals('true'));
      expect(upstreamHits, equals(0));
      final decoded = json.decode(result.body) as Map<String, dynamic>;
      expect(decoded, equals({'mocked': true, 'message': 'from daxy'}));

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(gui.requests, hasLength(1));
      expect(gui.intercepted, hasLength(1));
      expect(gui.intercepted.first.interceptorId, equals('short-circuit-1'));
      expect(gui.intercepted.first.requestId, equals(gui.requests.first.id));
      expect(gui.responses, hasLength(1));
      expect(gui.responses.first.context['status'], equals(201));

      await gui.peer.close();
    });

    test('rewrites HTTP request before forwarding to upstream when request interceptor responds with request', () async {
      final interceptor = ProxyInterceptor(
        conditions: [
          InterceptorCondition(contextPath: 'method', criteria: 'POST'),
        ],
        enabled: true,
        id: 'rewrite-req-1',
        interceptorName: 'Rewrite Request',
        on: ProxyOnType.request,
        plugin: 'http',
        responder: InterceptorResponder(
          context: {
            'headers': {
              'content-type': 'text/plain',
              'x-custom-req': 'rewritten-header',
            },
            'body': 'rewritten-body-content',
          },
          respondTo: ProxyOnType.request,
        ),
        uri: 'http://localhost:${upstream.port}/rewrite-req',
        variables: {},
      );
      interceptorRepo.interceptors[interceptor.id] = interceptor;

      final result = await sendProxiedRequest(
        body: 'original-body-content',
        headers: {'x-custom-req': 'original-header'},
        method: 'POST',
        path: '/rewrite-req',
      );

      expect(result.statusCode, equals(200));
      expect(upstreamHits, equals(1));
      expect(lastUpstreamHeader, equals('rewritten-header'));
      expect(lastUpstreamBody, equals('rewritten-body-content'));

      final decoded = json.decode(result.body) as Map<String, dynamic>;
      expect(decoded['echoHeader'], equals('rewritten-header'));
      expect(decoded['echoBody'], equals('rewritten-body-content'));
    });

    test(
      'rewrites HTTP response from upstream when response interceptor matches',
      () async {
        final gui = await connectGui();

        final interceptor = ProxyInterceptor(
          conditions: [
            InterceptorCondition(contextPath: 'method', criteria: 'GET'),
          ],
          enabled: true,
          id: 'rewrite-res-1',
          interceptorName: 'Rewrite Response',
          on: ProxyOnType.response,
          plugin: 'http',
          responder: InterceptorResponder(
            context: {
              'status': 202,
              'headers': {
                'content-type': 'application/json',
                'x-rewritten-res': 'yes',
              },
              'body': json.encode({'rewritten': true}),
            },
            respondTo: ProxyOnType.response,
          ),
          uri: 'http://localhost:${upstream.port}/rewrite-res',
          variables: {},
        );
        interceptorRepo.interceptors[interceptor.id] = interceptor;

        final result = await sendProxiedRequest(path: '/rewrite-res');

        expect(upstreamHits, equals(1));
        expect(result.statusCode, equals(202));
        expect(result.headers.value('x-rewritten-res'), equals('yes'));
        final decoded = json.decode(result.body) as Map<String, dynamic>;
        expect(decoded, equals({'rewritten': true}));

        await Future<void>.delayed(const Duration(milliseconds: 50));

        expect(gui.requests, hasLength(1));
        expect(gui.intercepted, hasLength(1));
        expect(gui.intercepted.first.interceptorId, equals('rewrite-res-1'));
        expect(gui.responses, hasLength(1));
        expect(gui.responses.first.context['status'], equals(202));

        await gui.peer.close();
      },
    );

    test('evaluates transient variables and notifies GUI when interceptor matches HTTP proxy request', () async {
      final gui = await connectGui();

      final interceptor = ProxyInterceptor(
        conditions: [
          InterceptorCondition(contextPath: 'method', criteria: 'POST'),
        ],
        enabled: true,
        id: 'vars-inter-1',
        interceptorName: 'Transient Variable Extractor',
        on: ProxyOnType.request,
        plugin: 'http',
        responder: InterceptorResponder(
          context: {
            'status': 200,
            'headers': {'content-type': 'application/json'},
            'body': json.encode({'token': 'secret-jwt-123'}),
          },
          respondTo: ProxyOnType.response,
        ),
        uri: 'http://localhost:${upstream.port}/auth',
        variables: {
          'capturedMethod': r'${method}',
          'capturedToken': r'${responseBody.token}',
        },
      );
      interceptorRepo.interceptors[interceptor.id] = interceptor;

      final result = await sendProxiedRequest(
        body: '{"user":"alice"}',
        method: 'POST',
        path: '/auth',
      );

      expect(result.statusCode, equals(200));
      expect(
        variableRepo.transient,
        equals({'capturedMethod': 'POST', 'capturedToken': 'secret-jwt-123'}),
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(gui.transientVars, hasLength(1));
      expect(
        gui.transientVars.first.variables,
        equals({'capturedMethod': 'POST', 'capturedToken': 'secret-jwt-123'}),
      );

      await gui.peer.close();
    });

    test('produces identical interceptor result for HTTP proxy and WebSocket requests', () async {
      final targetUri = Uri.parse(
        'http://localhost:${upstream.port}/shared-endpoint',
      );
      final interceptor = ProxyInterceptor(
        conditions: [],
        enabled: true,
        id: 'shared-1',
        interceptorName: 'Shared Interceptor',
        on: ProxyOnType.request,
        plugin: 'http',
        responder: InterceptorResponder(
          context: {
            'status': 200,
            'headers': {'content-type': 'application/json'},
            'body': json.encode({'source': 'interceptor', 'ok': true}),
          },
          respondTo: ProxyOnType.response,
        ),
        uri: targetUri.toString(),
        variables: {},
      );
      interceptorRepo.interceptors[interceptor.id] = interceptor;

      // 1. Send via HTTP proxy
      final proxyResult = await sendProxiedRequest(path: '/shared-endpoint');

      // 2. Send via WebSocket application peer
      final appChannel = IOWebSocketChannel.connect(
        'ws://localhost:${wsServer.port}',
      );
      final appPeer = Peer(appChannel.cast<String>());
      unawaited(appPeer.listen());
      await RpcMethod.attach.send(
        appPeer,
        AttachParams(name: 'test-app', type: AttachType.application),
      );

      final wsResult = await RpcMethod.proxy.send(
        appPeer,
        ProxyParams(
          request: DaxyProxyEntry(
            context: {'headers': <String, String>{}, 'body': null},
            method: 'GET',
            plugin: 'http',
            uri: targetUri,
          ),
        ),
      );

      expect(proxyResult.statusCode, equals(wsResult.context['status']));
      expect(
        json.decode(proxyResult.body),
        equals(json.decode(wsResult.context['body'] as String)),
      );

      await appPeer.close();
    });

    test('supports multiple headless clients alongside GUI without disconnecting GUI and broadcasts notifications to all', () async {
      final gui = await connectGui();
      final headless1 = await connectClient(
        name: 'headless-1',
        type: AttachType.headless,
      );
      final headless2 = await connectClient(
        name: 'headless-2',
        type: AttachType.headless,
      );

      expect(daxyServer.gui, isNotNull);
      expect(daxyServer.headlessClients, hasLength(2));

      await sendProxiedRequest(path: '/broadcast-test');
      await Future<void>.delayed(const Duration(milliseconds: 50));

      for (final client in [gui, headless1, headless2]) {
        expect(client.requests, hasLength(1));
        expect(client.requests.first.uri.path, equals('/broadcast-test'));
        expect(client.responses, hasLength(1));
      }

      await headless1.peer.close();
      await headless2.peer.close();
      await gui.peer.close();
    });

    test(
      'requestGui returns null when only headless clients are connected',
      () async {
        final headless = await connectClient(
          name: 'headless-only',
          type: AttachType.headless,
        );

        expect(daxyServer.gui, isNull);
        expect(daxyServer.headlessClients, hasLength(1));

        final result = await daxyServer.requestGui(
          RpcMethod.evaluateExpression,
          EvaluateExpressionParams.fromGui(
            expression: r'${method}',
            request: DaxyProxyEntry(
              context: const {},
              method: 'GET',
              plugin: 'http',
              uri: Uri.parse('http://localhost/test'),
            ),
            response: null,
          ),
        );

        expect(result, isNull);

        await headless.peer.close();
      },
    );

    test('ignore and record filter logging and client notifications with ignore taking precedence', () async {
      Future<List<String>> runScenario({
        required Future<void> Function(
          Future<({int statusCode, HttpHeaders headers, String body})>
          Function({String method, required String path})
          send,
        )
        exercise,
        List<RequestFilterRule>? ignore,
        List<RequestFilterRule>? record,
      }) async {
        final server = DaxyServer(
          intersceptorFactory: () => interceptorRepo,
          loggingService: LoggingService(level: Level.OFF),
          persistenceFactory: ({required PersistenceChanged onChanged}) =>
              PersistenceRepository(onChanged: onChanged, root: tempDir),
          variableFactory: () => variableRepo,
        );
        final ws = await server.serve(
          address: InternetAddress.loopbackIPv4,
          ca: ca,
          ignore: ignore,
          port: 0,
          proxyPort: 0,
          record: record,
        );

        final channel = IOWebSocketChannel.connect('ws://localhost:${ws.port}');
        final peer = Peer(channel.cast<String>());
        final recordedPaths = <String>[];
        peer.registerMethod(RpcNotification.onRequest.name, (Parameters p) {
          final entry = DaxyProxyEntry.fromJson(
            p.asMap.cast<String, dynamic>(),
          );
          recordedPaths.add(entry.uri.path);
        });
        unawaited(peer.listen());
        await RpcMethod.attach.send(
          peer,
          AttachParams(name: 'filter-gui', type: AttachType.gui),
        );

        Future<({int statusCode, HttpHeaders headers, String body})> send({
          String method = 'GET',
          required String path,
        }) async {
          final proxyPort = server.proxyServer!.port!;
          final client = HttpClient()
            ..findProxy = ((_) => 'PROXY localhost:$proxyPort');
          try {
            final uri = Uri.parse('http://localhost:${upstream.port}$path');
            final req = await client.openUrl(method, uri);
            final resp = await req.close();
            final body = await utf8.decodeStream(resp);
            return (
              statusCode: resp.statusCode,
              headers: resp.headers,
              body: body,
            );
          } finally {
            client.close(force: true);
          }
        }

        await exercise(send);
        await Future<void>.delayed(const Duration(milliseconds: 50));

        await peer.close();
        server.dispose();
        return recordedPaths;
      }

      // 1. ignore only: matching requests are suppressed, others recorded.
      final paths1 = await runScenario(
        exercise: (send) async {
          await send(path: '/ignored');
          await send(method: 'DELETE', path: '/items/1');
          await send(method: 'GET', path: '/items/1');
        },
        ignore: [
          RequestFilterRule(url: r'/ignored$'),
          RequestFilterRule(method: 'DELETE', url: r'/items'),
        ],
      );
      expect(paths1, equals(['/items/1']));

      // 2. record only: only matching requests are recorded.
      final paths2 = await runScenario(
        exercise: (send) async {
          await send(method: 'GET', path: '/api/users');
          await send(method: 'POST', path: '/other');
          await send(method: 'POST', path: '/api/users');
        },
        record: [RequestFilterRule(method: 'POST', url: r'/api/')],
      );
      expect(paths2, equals(['/api/users']));

      // 3. both ignore and record: ignore wins when both match.
      final paths3 = await runScenario(
        exercise: (send) async {
          await send(path: '/api/secret');
          await send(path: '/api/public');
          await send(path: '/other');
        },
        ignore: [RequestFilterRule(url: r'/api/secret')],
        record: [RequestFilterRule(url: r'/api/')],
      );
      expect(paths3, equals(['/api/public']));
    });

    test('ignored requests still run interceptors and application onExecute without notifying GUI or headless', () async {
      final server = DaxyServer(
        intersceptorFactory: () => interceptorRepo,
        loggingService: LoggingService(level: Level.OFF),
        persistenceFactory: ({required PersistenceChanged onChanged}) =>
            PersistenceRepository(onChanged: onChanged, root: tempDir),
        variableFactory: () => variableRepo,
      );
      final ws = await server.serve(
        address: InternetAddress.loopbackIPv4,
        ca: ca,
        ignore: [RequestFilterRule(url: r'/ignored$')],
        port: 0,
        proxyPort: 0,
      );

      // Add a response interceptor that modifies the response body.
      final interceptor = ProxyInterceptor(
        conditions: [],
        enabled: true,
        id: 'ignored-test-interceptor',
        interceptorName: 'Modify Ignored Response',
        on: ProxyOnType.response,
        plugin: 'http',
        responder: InterceptorResponder(
          context: {'status': 200, 'body': 'intercepted-body'},
          respondTo: ProxyOnType.response,
        ),
        uri: r'.*/ignored$',
        variables: {},
      );
      await PersistenceRepository(onChanged: (_, _) {}, root: tempDir).write(
        collection: PersistCollection.interceptor,
        id: interceptor.id,
        value: interceptor.toJson(),
      );
      interceptorRepo.reload({interceptor.id: interceptor.toJson()});

      // Connect GUI client.
      final guiChannel = IOWebSocketChannel.connect(
        'ws://localhost:${ws.port}',
      );
      final guiPeer = Peer(guiChannel.cast<String>());
      final guiNotifications = <String>[];
      RpcNotification.onRequest.listen(
        guiPeer,
        (_) => guiNotifications.add('onRequest'),
      );
      RpcNotification.onResponse.listen(
        guiPeer,
        (_) => guiNotifications.add('onResponse'),
      );
      RpcNotification.intercepted.listen(
        guiPeer,
        (_) => guiNotifications.add('intercepted'),
      );
      unawaited(guiPeer.listen());
      await RpcMethod.attach.send(
        guiPeer,
        AttachParams(name: 'gui', type: AttachType.gui),
      );

      // Connect headless client.
      final headlessChannel = IOWebSocketChannel.connect(
        'ws://localhost:${ws.port}',
      );
      final headlessPeer = Peer(headlessChannel.cast<String>());
      final headlessNotifications = <String>[];
      RpcNotification.onRequest.listen(
        headlessPeer,
        (_) => headlessNotifications.add('onRequest'),
      );
      RpcNotification.onResponse.listen(
        headlessPeer,
        (_) => headlessNotifications.add('onResponse'),
      );
      RpcNotification.intercepted.listen(
        headlessPeer,
        (_) => headlessNotifications.add('intercepted'),
      );
      unawaited(headlessPeer.listen());
      await RpcMethod.attach.send(
        headlessPeer,
        AttachParams(name: 'headless', type: AttachType.headless),
      );

      // Connect application client.
      final appChannel = IOWebSocketChannel.connect(
        'ws://localhost:${ws.port}',
      );
      final appPeer = Peer(appChannel.cast<String>());
      var onExecuteCalled = 0;
      RpcMethod.onExecute.listen(appPeer, (params) async {
        onExecuteCalled++;
        return params.request.copyWith(
          context: {'status': 200, 'body': 'app-body'},
        );
      });
      unawaited(appPeer.listen());
      await RpcMethod.attach.send(
        appPeer,
        AttachParams(name: 'app', type: AttachType.application),
      );

      final entry = DaxyProxyEntry(
        context: {'headers': <String, String>{}},
        method: 'GET',
        plugin: 'http',
        uri: Uri.parse('https://example.com/ignored'),
      );
      final result = await RpcMethod.proxy.send(
        appPeer,
        ProxyParams(request: entry),
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(onExecuteCalled, 1);
      expect(result.context['body'], 'intercepted-body');
      expect(guiNotifications, isEmpty);
      expect(headlessNotifications, isEmpty);

      await appPeer.close();
      await headlessPeer.close();
      await guiPeer.close();
      server.dispose();
    });

    test(
      'queries headless client for interceptor response without persisting it',
      () async {
        final server = DaxyServer(
          intersceptorFactory: () => interceptorRepo,
          loggingService: LoggingService(level: Level.OFF),
          persistenceFactory: ({required PersistenceChanged onChanged}) =>
              PersistenceRepository(onChanged: onChanged, root: tempDir),
          variableFactory: () => variableRepo,
        );
        final ws = await server.serve(
          address: InternetAddress.loopbackIPv4,
          ca: ca,
          port: 0,
          proxyPort: 0,
        );

        final headlessChannel = IOWebSocketChannel.connect(
          'ws://localhost:${ws.port}',
        );
        final headlessPeer = Peer(headlessChannel.cast<String>());
        final interceptedNotifications = <InterceptedParams>[];
        RpcNotification.intercepted.listen(
          headlessPeer,
          interceptedNotifications.add,
        );
        RpcMethod.onIntercept.listen(headlessPeer, (params) async {
          if (params.response == null && params.request.uri.path == '/mock') {
            return InterceptResponse(
              interceptor: ProxyInterceptor(
                conditions: [],
                id: 'ephemeral-headless-interceptor',
                on: ProxyOnType.request,
                plugin: 'http',
                responder: InterceptorResponder(
                  context: {
                    'body': '{"from":"headless"}',
                    'headers': {'content-type': 'application/json'},
                    'status': 299,
                  },
                  respondTo: ProxyOnType.response,
                ),
                uri: '.*',
                variables: {},
              ),
            );
          }
          return const InterceptResponse.notIntercepted();
        });
        unawaited(headlessPeer.listen());
        await RpcMethod.attach.send(
          headlessPeer,
          AttachParams(name: 'interceptor-headless', type: AttachType.headless),
        );

        final proxyPort = server.proxyServer!.port!;
        final client = HttpClient()
          ..findProxy = ((_) => 'PROXY localhost:$proxyPort');
        try {
          // 1. Intercepted by headless client without contacting upstream.
          final mockReq = await client.openUrl(
            'GET',
            Uri.parse('http://localhost:${upstream.port}/mock'),
          );
          final mockResp = await mockReq.close();
          final mockBody = await utf8.decodeStream(mockResp);
          expect(mockResp.statusCode, 299);
          expect(mockBody, '{"from":"headless"}');
          expect(upstreamHits, 0);

          // 2. Not intercepted by headless client -> forwarded to upstream.
          final passReq = await client.openUrl(
            'GET',
            Uri.parse('http://localhost:${upstream.port}/pass'),
          );
          final passResp = await passReq.close();
          await utf8.decodeStream(passResp);
          expect(passResp.statusCode, 200);
          expect(upstreamHits, 1);
        } finally {
          client.close(force: true);
        }

        await Future<void>.delayed(const Duration(milliseconds: 50));

        // Verify the headless interceptor was NOT persisted on the server.
        expect(interceptorRepo.interceptors, isEmpty);
        final persistedDir = tempDir.childDirectory('interceptor');
        if (persistedDir.existsSync()) {
          expect(persistedDir.listSync(), isEmpty);
        }
        expect(interceptedNotifications.map((e) => e.interceptorId), [
          'ephemeral-headless-interceptor',
        ]);

        await headlessPeer.close();
        server.dispose();
      },
    );
  });
}
