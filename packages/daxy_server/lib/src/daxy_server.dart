import 'dart:async';
import 'dart:io';

import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:json_rpc_2/error_code.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:logging/logging.dart';
import 'package:template_expressions/template_expressions.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

class DaxyServer {
  DaxyServer({
    required InterceptorFactory intersceptorFactory,
    Logger? logger,
    required this._loggingService,
    required PersistenceFactory persistenceFactory,
    required VariableFactory variableFactory,
  }) : _logger = logger ?? Logger('DaxyServer') {
    _interceptor = intersceptorFactory();
    _persistence = persistenceFactory(onChanged: _onPersistenceChanged);
    _variable = variableFactory();
  }

  late final InterceptorRepository _interceptor;
  final LoggingService _loggingService;
  final Logger _logger;
  late final PersistenceRepository _persistence;
  late final VariableRepository _variable;

  DaxyApplication? _application;
  DaxyGui? _gui;
  HttpServer? _server;

  DaxyGui? get gui => _gui;

  void dispose() {
    _interceptor.dispose();
    _loggingService.dispose();
    _persistence.dispose();
    _variable.dispose();

    _application?.dispose();
    _gui?.dispose();
    _server?.close();
    _server = null;
  }

  Future<HttpServer> serve({InternetAddress? address, int port = 5433}) async {
    await _interceptor.initialize();
    await _loggingService.initialize();
    await _persistence.initialize();

    await _server?.close();
    _server = null;
    final list = await NetworkInterface.list(type: InternetAddressType.IPv4);

    address ??= list.first.addresses.first;
    final server = await HttpServer.bind('0.0.0.0', port);
    _logger.info('Listening on: ws://${address.address}:$port...');

    final connectedChannels = server
        .transform(WebSocketTransformer())
        .map(IOWebSocketChannel.new);
    connectedChannels.listen((WebSocketChannel socket) async {
      final peer = Peer(socket.cast<String>());

      void Function()? onDisconnect;
      RpcMethod.attach.listen(peer, (params) async {
        _logger.info(
          '${params.type.name.toUpperCase()} connected: ${params.name}',
        );

        switch (params.type) {
          case AttachType.application:
            _application?.dispose();
            late final DaxyApplication application;
            application = DaxyApplication(
              onRequest: _onRequest,
              peer: peer,
              server: this,
            );
            onDisconnect = () {
              if (_application == application) {
                _logger.info('Application disconnected');
                _application = null;
              }
            };
            _application = application;
            application.initialize();
            break;
          case AttachType.gui:
            _gui?.dispose();
            _gui = null;
            late final DaxyGui gui;
            gui = DaxyGui(
              peer: peer,
              persistenceRepository: _persistence,
              interceptorRepository: _interceptor,
              variableRepository: _variable,
            );
            _gui = gui;
            onDisconnect = () {
              if (_gui == gui) {
                _logger.info('GUI disconnected');
                _gui = null;
              }
            };

            gui.initialize();

            for (final collection in PersistCollection.values) {
              await _persistence.readAll(collection: collection);
            }
            break;
        }
        return params;
      });

      await peer.listen();
      if (onDisconnect != null) {
        onDisconnect!();
      }
    });
    _server = server;

    return server;
  }

  void _onPersistenceChanged(
    PersistCollection collection,
    Map<String, dynamic> entries,
  ) {
    _logger.finest(
      'Notification received to reload persistence for: $collection',
    );
    switch (collection) {
      case PersistCollection.interceptor:
        _interceptor.reload(entries);
        break;
      case PersistCollection.variable:
        _variable.reload(entries);
        break;
    }

    final gui = _gui;
    if (gui != null) {
      _logger.finest('Sending persistence notification to GUI: $collection');

      final peer = _gui?.peer;
      if (peer != null) {
        RpcNotification.onPersistenceChanged.send(
          peer,
          PersistenceParams(
            collection: collection,
            mode: PersistMode.readAll,
            value: entries,
          ),
        );
      }
    }
  }

  Future<DaxyProxyEntry> _onRequest(ProxyParams params) async {
    try {
      final request = params.request;

      var (req, res, inter) = await _interceptor.applyRequestInterceptor(
        request: request,
        variables: _variable.variables,
      );

      final gui = _gui;
      if (gui != null) {
        RpcNotification.onRequest.send(gui.peer, req ?? request);
        if (inter != null) {
          RpcNotification.intercepted.send(
            gui.peer,
            InterceptedParams(interceptorId: inter.id, requestId: request.id),
          );
        }
      }

      if (res == null) {
        final peer = _application?.peer;
        if (peer == null) {
          throw RpcException(
            RpcErrorCode.noApplicationConnected.index,
            'No application connected to handle request: [${request.method}] ${request.uri}',
          );
        }

        res = await RpcMethod.onExecute.send(
          peer,
          params.copyWith(request: req ?? request),
        );

        (_, res, inter) = await _interceptor.applyResponseInterceptor(
          request: req ?? request,
          response: res,
          variables: _variable.variables,
        );
      }

      if (res == null) {
        throw RpcException(
          RpcErrorCode.noResponseFromApplication.index,
          'No response received from application for request: [${request.method}] ${request.uri}',
        );
      }

      if (gui != null) {
        if (inter != null) {
          RpcNotification.intercepted.send(
            gui.peer,
            InterceptedParams(interceptorId: inter.id, requestId: request.id),
          );
        }
        RpcNotification.onResponse.send(gui.peer, res.copyWith(id: request.id));
      }

      if (inter != null && inter.variables.isNotEmpty) {
        final vars = <String, dynamic>{};

        for (final entry in inter.variables.entries) {
          final value = Template(entry.value).evaluate(
            context: InterceptorContext(
              request: request,
              response: res,
              templateContext: _interceptor.templateContext,
              vars: _variable.variables,
            ).asContext(),
          );

          vars[entry.key] = value;
        }

        _onTransientVariablesChanged(vars);
      }

      return res;
    } on RpcException catch (_) {
      rethrow;
    } catch (e, stack) {
      throw RpcException(SERVER_ERROR, '$e\n$stack');
    }
  }

  void _onTransientVariablesChanged(Map<String, dynamic> vars) {
    _variable.updateTransient(vars);
    final gui = _gui;

    if (gui != null) {
      RpcNotification.onTransientVariablesChanged.send(
        gui.peer,
        TransientVariablesParams(variables: vars),
      );
    }
  }
}
