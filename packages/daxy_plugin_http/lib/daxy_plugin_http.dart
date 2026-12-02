/// An `http.Client` plugin that routes traffic through a [DaxyClient].
///
/// [ProxiedClient] lets an existing `package:http` program transparently send
/// its requests through the Daxy proxy so that Daxy interceptors can observe or
/// rewrite them.
library;

export 'src/client/proxied_client.dart';
