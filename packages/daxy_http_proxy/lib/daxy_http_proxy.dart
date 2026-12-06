/// A Dart-based HTTPS intercepting proxy.
///
/// Intercepts HTTP CONNECT tunnels, performs TLS termination using a
/// dynamically generated certificate signed by a local CA, and re-encrypts
/// traffic upstream.
library;

export 'src/certificate_authority.dart';
export 'src/certificate_helper.dart';
export 'src/install_cert.dart';
export 'src/interceptor.dart';
export 'src/proxy_connection.dart';
export 'src/proxy_server.dart';
