import 'dart:async';
import 'dart:io';

import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/io.dart';

void main() {
  group('DaxyClient', () {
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

    DaxyProxyEntry makeEntry({
      Map<String, dynamic>? context,
      String? id,
      String method = 'GET',
      String plugin = 'http',
      Uri? uri,
    }) => DaxyProxyEntry(
      context: context ?? {'statusCode': 200},
      id: id,
      method: method,
      plugin: plugin,
      uri: uri ?? Uri.parse('https://example.com/api'),
    );

    /// Starts accepting WebSocket connections on [server], invoking [onPeer]
    /// for each connected client before `peer.listen()` is started.
    void listenForClients(void Function(Peer peer, WebSocket socket) onPeer) {
      server.listen((request) async {
        final socket = await WebSocketTransformer.upgrade(request);
        serverSockets.add(socket);
        final channel = IOWebSocketChannel(socket);
        final peer = Peer(channel.cast<String>());
        serverPeers.add(peer);
        onPeer(peer, socket);
        // ignore: unawaited_futures
        peer.listen();
      });
    }

    test('uses default uri when not provided', () {
      final client = DaxyClient();
      expect(client.uri, Uri.parse('ws://localhost:5433'));
    });

    test('connects and sends attach with application name', () async {
      final attached = Completer<AttachParams>();
      final records = <LogRecord>[];
      final logger = Logger.detached('test_daxy_client')
        ..level = Level.ALL
        ..onRecord.listen(records.add);

      listenForClients((peer, _) {
        RpcMethod.attach.listen(peer, (params) async {
          if (!attached.isCompleted) {
            attached.complete(params);
          }
          return params;
        });
      });

      final client = DaxyClient(
        application: 'my_app',
        logger: logger,
        reconnectTime: const Duration(milliseconds: 50),
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      final params = await attached.future.timeout(const Duration(seconds: 5));

      expect(params.name, 'my_app');
      expect(
        records.any((r) => r.message.contains('Connected to Daxy...')),
        isTrue,
      );
    });

    test('connects with default application name when omitted', () async {
      final attached = Completer<AttachParams>();

      listenForClients((peer, _) {
        RpcMethod.attach.listen(peer, (params) async {
          if (!attached.isCompleted) {
            attached.complete(params);
          }
          return params;
        });
      });

      final client = DaxyClient(
        logger: Logger.detached('test_default_app')..level = Level.OFF,
        reconnectTime: const Duration(milliseconds: 50),
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      final params = await attached.future.timeout(const Duration(seconds: 5));

      expect(params.name, '<unknown>');
    });

    test('proxy throws when client is not connected', () async {
      final client = DaxyClient(
        logger: Logger.detached('test_not_connected')..level = Level.OFF,
        uri: serverUri(),
      );

      await expectLater(
        client.proxy(onExecute: () async => makeEntry(), request: makeEntry()),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Unable to call Daxy to record request.'),
          ),
        ),
      );
    });

    test('proxy throws when server returns null', () async {
      final attached = Completer<void>();

      listenForClients((peer, _) {
        RpcMethod.attach.listen(peer, (params) async {
          if (!attached.isCompleted) attached.complete();
          return params;
        });
        peer.registerMethod(RpcMethod.proxy.name, (_) => null);
      });

      final client = DaxyClient(
        logger: Logger.detached('test_null_result')..level = Level.OFF,
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      await attached.future.timeout(const Duration(seconds: 5));

      var executed = false;
      await expectLater(
        client.proxy(
          onExecute: () async {
            executed = true;
            return makeEntry();
          },
          request: makeEntry(),
        ),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Unable to call Daxy to record request.'),
          ),
        ),
      );
      expect(executed, isFalse);
    });

    test(
      'proxy returns intercepted response without calling onExecute',
      () async {
        final attached = Completer<void>();
        late Peer serverPeer;

        listenForClients((peer, _) {
          serverPeer = peer;
          RpcMethod.attach.listen(peer, (params) async {
            if (!attached.isCompleted) attached.complete();
            return params;
          });
          RpcMethod.proxy.listen(peer, (params) async {
            return params.request.copyWith(
              context: {'statusCode': 200, 'body': 'intercepted'},
            );
          });
        });

        final client = DaxyClient(
          logger: Logger.detached('test_intercepted')..level = Level.OFF,
          uri: serverUri(),
        );
        addTearDown(client.disconnect);

        client.connect();
        await attached.future.timeout(const Duration(seconds: 5));

        final request = makeEntry(id: 'req-intercepted');
        var executed = false;
        final response = await client.proxy(
          onExecute: () async {
            executed = true;
            return request;
          },
          request: request,
        );

        expect(executed, isFalse);
        expect(response.id, 'req-intercepted');
        expect(response.context['body'], 'intercepted');

        // Callback must have been removed after proxy completed.
        await expectLater(
          RpcMethod.onExecute.send(serverPeer, ProxyParams(request: request)),
          throwsA(
            isA<RpcException>().having(
              (e) => e.code,
              'code',
              RpcErrorCode.noExecuteForIndex.index,
            ),
          ),
        );
      },
    );

    test(
      'proxy invokes onExecute when server calls back and removes callback',
      () async {
        final attached = Completer<void>();
        late Peer serverPeer;

        listenForClients((peer, _) {
          serverPeer = peer;
          RpcMethod.attach.listen(peer, (params) async {
            if (!attached.isCompleted) attached.complete();
            return params;
          });
          RpcMethod.proxy.listen(peer, (params) async {
            return RpcMethod.onExecute.send(peer, params);
          });
        });

        final client = DaxyClient(
          logger: Logger.detached('test_on_execute')..level = Level.OFF,
          uri: serverUri(),
        );
        addTearDown(client.disconnect);

        client.connect();
        await attached.future.timeout(const Duration(seconds: 5));

        final request = makeEntry(id: 'req-live');
        var executeCount = 0;
        final response = await client.proxy(
          onExecute: () async {
            executeCount++;
            return request.copyWith(
              context: {'statusCode': 201, 'body': 'live'},
            );
          },
          request: request,
        );

        expect(executeCount, 1);
        expect(response.id, 'req-live');
        expect(response.context['statusCode'], 201);
        expect(response.context['body'], 'live');

        // Calling onExecute again for the same id should fail because it was removed.
        await expectLater(
          RpcMethod.onExecute.send(serverPeer, ProxyParams(request: request)),
          throwsA(
            isA<RpcException>().having(
              (e) => e.code,
              'code',
              RpcErrorCode.noExecuteForIndex.index,
            ),
          ),
        );
      },
    );

    test('onExecute throws RpcException for unknown request id', () async {
      final attached = Completer<void>();
      late Peer serverPeer;

      listenForClients((peer, _) {
        serverPeer = peer;
        RpcMethod.attach.listen(peer, (params) async {
          if (!attached.isCompleted) attached.complete();
          return params;
        });
      });

      final client = DaxyClient(
        logger: Logger.detached('test_unknown_id')..level = Level.OFF,
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      await attached.future.timeout(const Duration(seconds: 5));

      final unknown = makeEntry(id: 'missing-id');
      await expectLater(
        RpcMethod.onExecute.send(serverPeer, ProxyParams(request: unknown)),
        throwsA(
          isA<RpcException>().having(
            (e) => e.code,
            'code',
            RpcErrorCode.noExecuteForIndex.index,
          ),
        ),
      );
    });

    test('proxy cleans up callback when RPC request fails', () async {
      final attached = Completer<void>();
      late Peer serverPeer;

      listenForClients((peer, _) {
        serverPeer = peer;
        RpcMethod.attach.listen(peer, (params) async {
          if (!attached.isCompleted) attached.complete();
          return params;
        });
        RpcMethod.proxy.listen(peer, (_) async {
          throw RpcException(500, 'server failure');
        });
      });

      final client = DaxyClient(
        logger: Logger.detached('test_rpc_error')..level = Level.OFF,
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      await attached.future.timeout(const Duration(seconds: 5));

      final request = makeEntry(id: 'req-fail');
      await expectLater(
        client.proxy(onExecute: () async => request, request: request),
        throwsA(isA<RpcException>()),
      );

      // Callback should have been cleaned up in finally block.
      await expectLater(
        RpcMethod.onExecute.send(serverPeer, ProxyParams(request: request)),
        throwsA(
          isA<RpcException>().having(
            (e) => e.code,
            'code',
            RpcErrorCode.noExecuteForIndex.index,
          ),
        ),
      );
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

      final client = DaxyClient(
        logger: Logger.detached('test_reconnect')..level = Level.OFF,
        reconnectTime: const Duration(milliseconds: 50),
        uri: serverUri(),
      );
      addTearDown(client.disconnect);

      client.connect();
      await firstAttached.future.timeout(const Duration(seconds: 5));

      // Wait briefly so the attach response finishes sending, then close the
      // first connection from the server side.
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await firstSocket.close();

      await secondAttached.future.timeout(const Duration(seconds: 5));
      expect(attachCount, greaterThanOrEqualTo(2));
    });

    test(
      'disconnect stops reconnection and rejects subsequent proxy calls',
      () async {
        var attachCount = 0;
        final firstAttached = Completer<void>();

        listenForClients((peer, _) {
          RpcMethod.attach.listen(peer, (params) async {
            attachCount++;
            if (!firstAttached.isCompleted) firstAttached.complete();
            return params;
          });
        });

        final client = DaxyClient(
          logger: Logger.detached('test_disconnect')..level = Level.OFF,
          reconnectTime: const Duration(milliseconds: 50),
          uri: serverUri(),
        );

        client.connect();
        await firstAttached.future.timeout(const Duration(seconds: 5));

        await client.disconnect();
        await Future<void>.delayed(const Duration(milliseconds: 150));

        expect(attachCount, 1);
        await expectLater(
          client.proxy(
            onExecute: () async => makeEntry(),
            request: makeEntry(),
          ),
          throwsA(isA<Exception>()),
        );
      },
    );
  });
}
