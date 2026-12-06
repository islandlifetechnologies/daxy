import 'dart:async';
import 'dart:io';

import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';

void main() {
  DaxyProxyEntry makeEntry({String id = 'entry-1'}) => DaxyProxyEntry(
    context: {'status': 200},
    id: id,
    method: 'GET',
    plugin: 'http',
    uri: Uri.parse('https://example.com/api'),
  );

  group('RPC Params serialization', () {
    test('AttachParams defaults name to type.toString() and round-trips', () {
      final defaults = AttachParams(type: AttachType.gui);
      expect(defaults.name, AttachType.gui.toString());

      final custom = AttachParams(name: 'my-app', type: AttachType.application);
      final decoded = AttachParams.fromJson(custom.toJson());
      expect(decoded.name, 'my-app');
      expect(decoded.type, AttachType.application);
    });

    test('ProxyParams copyWith and JSON round-trip', () {
      final req1 = makeEntry(id: 'r1');
      final req2 = makeEntry(id: 'r2');
      final params = ProxyParams(request: req1);

      final copied = params.copyWith(request: req2);
      expect(copied.request.id, 'r2');

      final decoded = ProxyParams.fromJson(copied.toJson());
      expect(decoded.request.id, 'r2');
    });

    test('InterceptedParams and TransientVariablesParams round-trip', () {
      const intercepted = InterceptedParams(
        interceptorId: 'i-1',
        requestId: 'r-1',
      );
      final decodedIntercepted = InterceptedParams.fromJson(
        intercepted.toJson(),
      );
      expect(decodedIntercepted.interceptorId, 'i-1');
      expect(decodedIntercepted.requestId, 'r-1');

      const vars = TransientVariablesParams(variables: {'token': 'xyz'});
      final decodedVars = TransientVariablesParams.fromJson(vars.toJson());
      expect(decodedVars.variables, {'token': 'xyz'});
    });

    test('PersistenceParams round-trips', () {
      const params = PersistenceParams(
        collection: PersistCollection.interceptor,
        key: 'k1',
        mode: PersistMode.write,
        value: {'enabled': true},
      );
      final decoded = PersistenceParams.fromJson(params.toJson());
      expect(decoded.collection, PersistCollection.interceptor);
      expect(decoded.key, 'k1');
      expect(decoded.mode, PersistMode.write);
      expect(decoded.value, {'enabled': true});
    });

    test('TestInterceptorParams and TestInterceptorResponse round-trip', () {
      final params = TestInterceptorParams(
        request: makeEntry(id: 'r1'),
        response: null,
      );
      final decodedParams = TestInterceptorParams.fromJson(params.toJson());
      expect(decodedParams.request.id, 'r1');
      expect(decodedParams.response, isNull);

      const response = TestInterceptorResponse(
        results: {'i-1': null, 'i-2': 'URI mismatch'},
      );
      final decodedResponse = TestInterceptorResponse.fromJson(
        response.toJson(),
      );
      expect(decodedResponse.results, {'i-1': null, 'i-2': 'URI mismatch'});
    });

    test(
      'EvaluateExpressionParams handles encodable and unencodable results',
      () {
        final req = makeEntry(id: 'r1');
        final res = makeEntry(id: 'r2');
        final fromGui = EvaluateExpressionParams.fromGui(
          expression: 'method',
          request: req,
          response: res,
        );
        final decodedGui = EvaluateExpressionParams.fromJson(fromGui.toJson());
        expect(decodedGui.expression, 'method');
        expect(decodedGui.request?.id, 'r1');
        expect(decodedGui.response?.id, 'r2');

        final fromServer = EvaluateExpressionParams.fromServer(result: 'GET');
        final decodedServer = EvaluateExpressionParams.fromJson(
          fromServer.toJson(),
        );
        expect(decodedServer.result, 'GET');

        final unencodable = EvaluateExpressionParams(
          response: res,
          result: Object(),
        );
        final jsonMap = unencodable.toJson();
        expect(jsonMap['result'], isA<Map<String, dynamic>>());
        expect((jsonMap['result'] as Map)['exception'], isNotEmpty);
      },
    );
  });

  group('RpcMethod and RpcNotification', () {
    late HttpServer server;
    late WebSocket serverSocket;
    late Peer clientPeer;
    late Peer serverPeer;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final serverPeerCompleter = Completer<Peer>();
      server.listen((request) async {
        serverSocket = await WebSocketTransformer.upgrade(request);
        final peer = Peer(IOWebSocketChannel(serverSocket).cast<String>());
        unawaited(peer.listen());
        serverPeerCompleter.complete(peer);
      });

      final clientChannel = IOWebSocketChannel.connect(
        'ws://localhost:${server.port}',
      );
      clientPeer = Peer(clientChannel.cast<String>());
      unawaited(clientPeer.listen());
      serverPeer = await serverPeerCompleter.future;
    });

    tearDown(() async {
      await clientPeer.close();
      await serverPeer.close();
      await serverSocket.close();
      await server.close(force: true);
    });

    test('RpcMethod.attach, proxy, and onExecute send and listen', () async {
      RpcMethod.attach.listen(serverPeer, (params) async => params);
      RpcMethod.proxy.listen(serverPeer, (params) async {
        return RpcMethod.onExecute.send(serverPeer, params);
      });
      RpcMethod.onExecute.listen(
        clientPeer,
        (params) async => params.request.copyWith(context: {'executed': true}),
      );

      final attachRes = await RpcMethod.attach.send(
        clientPeer,
        AttachParams(name: 'app', type: AttachType.application),
      );
      expect(attachRes.name, 'app');

      final proxyRes = await RpcMethod.proxy.send(
        clientPeer,
        ProxyParams(request: makeEntry(id: 'req-1')),
      );
      expect(proxyRes.id, 'req-1');
      expect(proxyRes.context['executed'], isTrue);
    });

    test(
      'RpcMethod.persist, evaluateExpression, and testInterceptors',
      () async {
        RpcMethod.persist.listen(serverPeer, (params) async => params);
        RpcMethod.evaluateExpression.listen(
          serverPeer,
          (params) async => EvaluateExpressionParams.fromServer(result: 'ok'),
        );
        RpcMethod.testInterceptors.listen(
          serverPeer,
          (params) async =>
              const TestInterceptorResponse(results: {'i1': null}),
        );

        final persistRes = await RpcMethod.persist.send(
          clientPeer,
          const PersistenceParams(
            collection: PersistCollection.variable,
            mode: PersistMode.readAll,
          ),
        );
        expect(persistRes.collection, PersistCollection.variable);

        final evalRes = await RpcMethod.evaluateExpression.send(
          clientPeer,
          EvaluateExpressionParams.fromGui(
            expression: '1 + 1',
            request: makeEntry(),
            response: null,
          ),
        );
        expect(evalRes.result, 'ok');

        final testRes = await RpcMethod.testInterceptors.send(
          clientPeer,
          TestInterceptorParams(request: makeEntry(), response: null),
        );
        expect(testRes.results, {'i1': null});
      },
    );

    test('RpcNotification variants deliver typed payloads', () async {
      final intercepted = Completer<InterceptedParams>();
      final persisted = Completer<PersistenceParams>();
      final onReq = Completer<DaxyProxyEntry>();
      final onRes = Completer<DaxyProxyEntry>();
      final onVars = Completer<TransientVariablesParams>();

      RpcNotification.intercepted.listen(clientPeer, intercepted.complete);
      RpcNotification.onPersistenceChanged.listen(
        clientPeer,
        persisted.complete,
      );
      RpcNotification.onRequest.listen(clientPeer, onReq.complete);
      RpcNotification.onResponse.listen(clientPeer, onRes.complete);
      RpcNotification.onTransientVariablesChanged.listen(
        clientPeer,
        onVars.complete,
      );

      RpcNotification.intercepted.send(
        serverPeer,
        const InterceptedParams(interceptorId: 'i1', requestId: 'r1'),
      );
      RpcNotification.onPersistenceChanged.send(
        serverPeer,
        const PersistenceParams(
          collection: PersistCollection.ignore,
          mode: PersistMode.readAll,
        ),
      );
      RpcNotification.onRequest.send(serverPeer, makeEntry(id: 'req'));
      RpcNotification.onResponse.send(serverPeer, makeEntry(id: 'res'));
      RpcNotification.onTransientVariablesChanged.send(
        serverPeer,
        const TransientVariablesParams(variables: {'k': 'v'}),
      );

      expect((await intercepted.future).interceptorId, 'i1');
      expect((await persisted.future).collection, PersistCollection.ignore);
      expect((await onReq.future).id, 'req');
      expect((await onRes.future).id, 'res');
      expect((await onVars.future).variables, {'k': 'v'});
    });
  });
}
