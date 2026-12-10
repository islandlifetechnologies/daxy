import 'dart:async';
import 'dart:io';

import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';

class _TestHeadlessClient({
  final FutureOr<ProxyInterceptor?> Function(
    DaxyProxyEntry request,
    DaxyProxyEntry? response,
  )?
  interceptorProvider,
  required super.logger,
  super.name = 'test-headless',
  required super.reconnectTime,
  required super.uri,
}) extends DaxyHeadlessClient {
  final List<InterceptedParams> interceptedEvents = [];
  final onConnectedCompleter = Completer<void>();
  final List<PersistenceParams> persistenceEvents = [];
  final List<DaxyProxyEntry> requests = [];
  final List<DaxyProxyEntry> responses = [];
  final List<TransientVariablesParams> transientVariableEvents = [];
  var connectedCount = 0;
  var disconnectedCount = 0;

  @override
  void onConnected() {
    connectedCount++;
    if (!onConnectedCompleter.isCompleted) {
      onConnectedCompleter.complete();
    }
  }

  @override
  void onDisconnected() {
    disconnectedCount++;
  }

  @override
  FutureOr<ProxyInterceptor?> onIntercept({
    required DaxyProxyEntry request,
    DaxyProxyEntry? response,
  }) => interceptorProvider?.call(request, response);

  @override
  void onIntercepted(InterceptedParams params) {
    interceptedEvents.add(params);
  }

  @override
  void onPersistenceChanged(PersistenceParams params) {
    persistenceEvents.add(params);
  }

  @override
  void onRequest(DaxyProxyEntry request) {
    requests.add(request);
  }

  @override
  void onResponse(DaxyProxyEntry response) {
    responses.add(response);
  }

  @override
  void onTransientVariablesChanged(TransientVariablesParams params) {
    transientVariableEvents.add(params);
  }
}

void main() {
  group('DaxyHeadlessClient', () {
    late HttpServer server;
    late List<Peer> serverPeers;
    late List<WebSocket> serverSockets;

    setUp(() async {
      serverPeers = [];
      serverSockets = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    });

    tearDown(() async {
      for (final peer in serverPeers) {
        await peer.close();
      }
      for (final socket in serverSockets) {
        await socket.close();
      }
      await server.close(force: true);
    });

    Uri serverUri() => Uri.parse('ws://localhost:${server.port}');

    DaxyProxyEntry makeEntry({String id = 'entry-1'}) => DaxyProxyEntry(
      context: {'status': 200},
      id: id,
      method: 'GET',
      plugin: 'http',
      uri: Uri.parse('https://example.com/api'),
    );

    void listenForClients(void Function(Peer peer, WebSocket socket) onPeer) {
      server.listen((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        serverSockets.add(socket);
        final peer = Peer(IOWebSocketChannel(socket).cast<String>());
        serverPeers.add(peer);
        onPeer(peer, socket);
        // ignore: unawaited_futures
        peer.listen();
      });
    }

    test('uses default uri when omitted', () {
      final client = DaxyHeadlessClient();
      expect(client.uri, Uri.parse('ws://localhost:5433'));
      expect(client.isConnected, isFalse);
    });

    test('connects, attaches as headless, and handles onIntercept', () async {
      final attached = Completer<AttachParams>();
      late Peer serverPeer;

      listenForClients((peer, _) {
        serverPeer = peer;
        RpcMethod.attach.listen(peer, (params) async {
          if (!attached.isCompleted) attached.complete(params);
          return params;
        });
      });

      final customInterceptor = ProxyInterceptor(
        conditions: [],
        id: 'headless-inter-1',
        on: ProxyOnType.request,
        plugin: 'http',
        responder: InterceptorResponder(
          context: {'status': 200, 'body': 'mocked'},
          respondTo: ProxyOnType.response,
        ),
        uri: '.*',
        variables: {},
      );

      final client = _TestHeadlessClient(
        interceptorProvider: (req, res) =>
            req.uri.path == '/intercept' ? customInterceptor : null,
        logger: Logger.detached('test_headless')..level = Level.OFF,
        name: 'my-headless',
        reconnectTime: const Duration(milliseconds: 50),
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      final attachParams = await attached.future.timeout(
        const Duration(seconds: 5),
      );
      await client.onConnectedCompleter.future.timeout(
        const Duration(seconds: 5),
      );
      expect(attachParams.name, 'my-headless');
      expect(attachParams.type, AttachType.headless);
      expect(client.isConnected, isTrue);
      expect(client.connectedCount, 1);

      final interceptedRes = await RpcMethod.onIntercept.send(
        serverPeer,
        InterceptParams(
          request: DaxyProxyEntry(
            context: {},
            method: 'GET',
            plugin: 'http',
            uri: Uri.parse('https://example.com/intercept'),
          ),
        ),
      );
      expect(interceptedRes.isIntercepted, isTrue);
      expect(interceptedRes.interceptor?.id, 'headless-inter-1');

      final notInterceptedRes = await RpcMethod.onIntercept.send(
        serverPeer,
        InterceptParams(
          request: DaxyProxyEntry(
            context: {},
            method: 'GET',
            plugin: 'http',
            uri: Uri.parse('https://example.com/pass'),
          ),
        ),
      );
      expect(notInterceptedRes.isIntercepted, isFalse);
      expect(notInterceptedRes.interceptor, isNull);
    });

    test('dispatches server notifications to overridable hooks', () async {
      final attached = Completer<void>();
      late Peer serverPeer;

      listenForClients((peer, _) {
        serverPeer = peer;
        RpcMethod.attach.listen(peer, (params) async {
          if (!attached.isCompleted) attached.complete();
          return params;
        });
      });

      final client = _TestHeadlessClient(
        logger: Logger.detached('test_headless_notify')..level = Level.OFF,
        reconnectTime: const Duration(milliseconds: 50),
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      await attached.future.timeout(const Duration(seconds: 5));

      RpcNotification.onRequest.send(serverPeer, makeEntry(id: 'r1'));
      RpcNotification.onResponse.send(serverPeer, makeEntry(id: 'r2'));
      RpcNotification.intercepted.send(
        serverPeer,
        const InterceptedParams(interceptorId: 'i1', requestId: 'r1'),
      );
      RpcNotification.onPersistenceChanged.send(
        serverPeer,
        const PersistenceParams(
          collection: PersistCollection.interceptor,
          mode: PersistMode.readAll,
        ),
      );
      RpcNotification.onTransientVariablesChanged.send(
        serverPeer,
        const TransientVariablesParams(variables: {'x': 1}),
      );

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(client.requests.map((e) => e.id), ['r1']);
      expect(client.responses.map((e) => e.id), ['r2']);
      expect(client.interceptedEvents.map((e) => e.interceptorId), ['i1']);
      expect(client.persistenceEvents, hasLength(1));
      expect(client.transientVariableEvents.first.variables, {'x': 1});
    });

    test('reconnects automatically when server closes connection', () async {
      var attachCount = 0;
      final firstAttached = Completer<void>();
      final secondAttached = Completer<void>();
      late WebSocket firstSocket;

      listenForClients((peer, socket) {
        RpcMethod.attach.listen(peer, (params) async {
          attachCount++;
          if (attachCount == 1) {
            firstSocket = socket;
            if (!firstAttached.isCompleted) firstAttached.complete();
          } else if (attachCount == 2) {
            if (!secondAttached.isCompleted) secondAttached.complete();
          }
          return params;
        });
      });

      final client = _TestHeadlessClient(
        logger: Logger.detached('test_headless_reconnect')..level = Level.OFF,
        reconnectTime: const Duration(milliseconds: 50),
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      await firstAttached.future.timeout(const Duration(seconds: 5));

      await Future<void>.delayed(const Duration(milliseconds: 20));
      await firstSocket.close();

      await secondAttached.future.timeout(const Duration(seconds: 5));
      expect(attachCount, greaterThanOrEqualTo(2));
      expect(client.disconnectedCount, greaterThanOrEqualTo(1));

      await client.disconnect();
      expect(client.isConnected, isFalse);
    });
  });
}
