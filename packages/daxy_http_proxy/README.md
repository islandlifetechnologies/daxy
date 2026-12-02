# dart_proxy

A Dart-based **intercepting HTTP/HTTPS proxy** (MITM proxy).

The proxy intercepts HTTP `CONNECT` tunnels, performs TLS termination using a dynamically generated certificate signed by a local CA, forwards the decrypted request to the upstream server over a fresh TLS connection, and re-encrypts the response before sending it back to the client.

## Features

- **HTTPS MITM interception** — decrypts and re-encrypts TLS traffic using per-host certificates signed by a local CA.
- **Plain HTTP proxying** — forwards plain HTTP requests to the upstream.
- **Interceptor pipeline** — plug in custom `ProxyInterceptor` implementations to inspect or mutate any request/response.
- **Per-host cert caching** — leaf certificates are generated once and cached for the lifetime of the process.
- **CA persistence** — export the CA PEM and reload it on subsequent runs so you only need to install the root cert once.

---

## Quick Start

### 1. Run the proxy

```bash
dart run bin/dart_proxy.dart --port 8080
```

On first run, the CA certificate PEM is printed to stdout. Copy it and install it as a **Trusted Root Certificate** in your OS / browser.

To save the CA cert to a file instead:

```bash
dart run bin/dart_proxy.dart --export-ca ca.pem
```

### 2. Persist the CA across restarts

Generate a CA key pair once with the `gen_cert` helper, which writes `ca.pem` and `ca.key` to the current directory:

```bash
dart run bin/gen_cert.dart
```

On the next run the proxy automatically loads that key pair (looking for `ca.pem` / `ca.key` in the current directory) so you only need to install the root cert once:

```bash
# Subsequent runs pick up ca.pem / ca.key automatically
dart run bin/proxy.dart --port 8080
```

You can also have the proxy generate and persist the key pair for you with the `--generate-ca` flag, which writes `ca.pem` / `ca.key` to the current directory (overwriting any existing pair):

```bash
dart run bin/proxy.dart --generate-ca --port 8080
```

You can also load a key pair explicitly, which takes precedence over the auto-discovered files:

```bash
dart run bin/proxy.dart \
  --ca-cert ca.crt.pem \
  --ca-key  ca.key.pem \
  --port 8080
```

### 3. Configure your browser / system proxy

Set your HTTP(S) proxy to `http://localhost:8888`.

---

## CLI Options

<!-- markup:process

command: dart
args:
  - bin/proxy.dart
  - --help
working-directory: ${PWD}
output:
  fence: "```"
  fence-type: "bash"

/-->
<!-- markup:output -->

```bash
dart_proxy: 1.0.0
Usage: dart bin/proxy.dart [options]
-p, --port                Port to listen on.
                          (defaults to "8888")
    --host                Address to bind to. Use "0.0.0.0" to listen on all interfaces.
                          (defaults to "localhost")
    --ca                  Path to a PEM file containing both the CA certificate and key.
    --ca-cert             Path to an existing CA certificate PEM file to load.
    --ca-key              Path to an existing CA private key PEM file to load.
    --[no-]generate-ca    Generate a new CA key pair and write it to ca.pem / ca.key.
                          (defaults to on)
-l, --log                 Log level.
                          [ALL, FINEST, FINER, FINE, CONFIG, INFO (default), WARNING, SEVERE, SHOUT, OFF]
-h, --help                Print usage and exit.
-i, --install-ca          Install the CA certificate in your certificate trust store.
-v, --version             Print the version information.
```

<!-- /markup:output -->

---

## Using as a Library

```dart
import 'package:daxy_http_proxy/daxy_http_proxy.dart';

void main() async {
  final ca = CertificateAuthority.generate();

  final server = ProxyServer(
    ProxyServerConfig(
      port: 8080,
      ca: ca,
      interceptors: [MyLoggingInterceptor()],
    ),
  );

  await server.start();
  print('Proxy listening on port ${server.port}');
  print('Install this CA cert:\n${ca.caCertPem}');
}

class MyLoggingInterceptor extends ProxyInterceptor {
  @override
  Future<ProxyRequest> onRequest(ProxyRequest request) async {
    print('→ ${request.method} ${request.url}');
    return request;
  }

  @override
  Future<ProxyResponse> onResponse(
    ProxyRequest request,
    ProxyResponse response,
  ) async {
    print('← ${response.statusCode} ${request.url}');
    return response;
  }
}
```

---

## Architecture

```mermaid
flowchart TD
  Client[Client]
  Server[ProxyServer<br/>accepts raw TCP connections]
  Conn[ProxyConnection<br/>per-connection handler]
  Upstream([Upstream])

  Client -- "HTTP CONNECT host:443" --> Server
  Server --> Conn

  Conn -->|Plain HTTP| httpCli[HttpClient] --> Upstream
  Conn -->|CONNECT| established["200 Connection Established"]
  established --> term["SecureSocket.secureServer()<br/>TLS termination — forged leaf cert"]
  term --> parse["HttpServer.listenOn()<br/>parse decrypted HTTP"]
  parse --> pipeline[Interceptor pipeline]
  pipeline --> upstreamTls["SecureSocket.connect()<br/>new TLS to real upstream"]
  upstreamTls --> upCli[HttpClient] --> Upstream
```

The `CertificateAuthority` generates an RSA-2048 root CA on startup and signs per-host RSA-2048 leaf certificates on demand (cached per process).

---

## Security Notice

This tool is intended for **local development and debugging only**. Installing a custom root CA and running a MITM proxy allows full inspection of all HTTPS traffic routed through it. **Never use on production systems or without the explicit consent of all parties.**
