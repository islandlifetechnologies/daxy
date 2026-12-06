import 'dart:io';

import 'package:logging/logging.dart';

import 'certificate_authority.dart';
import 'interceptor.dart';
import 'proxy_connection.dart';

final _log = Logger('dart_proxy.server');

/// Configuration for the [ProxyServer].
class ProxyServerConfig({
  InternetAddress? address,

  /// The [CertificateAuthority] used to sign intercepted TLS certificates.
  required final CertificateAuthority ca,
  List<ProxyInterceptor>? interceptors,

  /// The port to listen on. Defaults to `8080`.
  final int port = 8080,
}) {
  this
    : address = address ?? InternetAddress.loopbackIPv4,
      interceptors = interceptors ?? [];

  /// The address to bind to. Defaults to `localhost`.
  final InternetAddress address;

  /// Interceptors that will be applied to every request/response pair.
  final List<ProxyInterceptor> interceptors;
}

/// An intercepting HTTP/HTTPS proxy server.
///
/// Listens for plain TCP connections from HTTP clients and supports:
/// - **HTTP CONNECT** tunnelling: intercepts the TLS layer using a certificate
///   signed by [ProxyServerConfig.ca] and decrypts/re-encrypts the traffic.
/// - **Plain HTTP** proxying: forwards requests to the upstream server.
///
/// Example:
/// ```dart
/// final ca = CertificateAuthority.generate();
/// final server = ProxyServer(ProxyServerConfig(ca: ca));
/// await server.start();
/// print('CA cert (install this in your OS trust store):');
/// print(ca.caCertPem);
/// ```
class ProxyServer(final ProxyServerConfig _config) {
  ServerSocket? _serverSocket;

  /// The bound [InternetAddress], available after [start] is called.
  InternetAddress? get address => _serverSocket?.address;

  /// Whether the server is currently running.
  bool get isRunning => _serverSocket != null;

  /// The bound port, available after [start] is called.
  int? get port => _serverSocket?.port;

  /// Starts the proxy server and begins accepting connections.
  Future<void> start() async {
    if (_serverSocket != null) {
      throw StateError('ProxyServer is already running.');
    }

    _serverSocket = await ServerSocket.bind(_config.address, _config.port);

    _log.info(
      'Proxy listening on ${_serverSocket!.address.host}:${_serverSocket!.port}',
    );

    _serverSocket!.listen(
      _onConnection,
      onError: (Object e, StackTrace s) {
        _log.severe('ServerSocket error', e, s);
      },
    );
  }

  /// Stops the proxy server and closes all resources.
  Future<void> stop() async {
    await _serverSocket?.close();
    _serverSocket = null;
    _log.info('Proxy stopped.');
  }

  void _onConnection(Socket socket) {
    _log.fine(
      'Accepted connection from ${socket.remoteAddress.host}:${socket.remotePort}',
    );
    ProxyConnection(
      ca: _config.ca,
      clientSocket: socket,
      interceptors: _config.interceptors,
    ).handle().catchError((Object e, StackTrace s) {
      _log.warning('Unhandled error in ProxyConnection', e, s);
    });
  }
}
