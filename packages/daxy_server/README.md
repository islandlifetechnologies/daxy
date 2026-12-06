# daxy_server

![Daxy Icon](https://raw.githubusercontent.com/islandlifetechnologies/daxy/main/packages/daxy/assets_src/icon.png)

See the [Daxy Documentation](../../documentation/README.md) for guides on expressions, protocols, and observer clients.

<!-- START doctoc -->

**Table of Contents**

- [Introduction](#introduction)
- [Architecture](#architecture)
  - [Peers](#peers)
- [Quick Start](#quick-start)
  - [1. Generate and Install the CA Certificate](#1-generate-and-install-the-ca-certificate)
  - [2. Start the Server](#2-start-the-server)
- [Configuration](#configuration)
- [Persistence & Data Directory](#persistence--data-directory)
- [Interceptors](#interceptors)
  - [How Matching Works](#how-matching-works)
  - [Template Context & Variables](#template-context--variables)
  - [Request Interceptor Example (Rewrite Request)](#request-interceptor-example-rewrite-request)
  - [Request Interceptor Example (Short-Circuit Mock Response)](#request-interceptor-example-short-circuit-mock-response)
  - [Response Interceptor Example (Modify Response & Set Transient Variables)](#response-interceptor-example-modify-response--set-transient-variables)
- [Programmatic Usage](#programmatic-usage)

<!-- END doctoc -->

## Introduction

`daxy_server` is the central server for [Daxy](https://github.com/islandlifetech/daxy). It coordinates:

- A **JSON-RPC 2.0 WebSocket server** (default port `5433`) for connecting Daxy applications, GUI clients, and headless observers.
- An optional **HTTP/HTTPS MITM proxy** (`ProxyServer` from `daxy_http_proxy`, default port `8888`) that routes traffic through the same interceptor pipeline.
- **YAML-backed persistence** with live file-watching for interceptors, variables, and ignore patterns.
- **Request and response interception** with regex/template matching, request rewriting, short-circuit mock responses, response modification, configurable delays, and transient variables.

---

## Architecture

```mermaid
flowchart LR
  HttpClient["HTTP/HTTPS Client"] -->|"proxyPort: 8888"| ProxyServer["ProxyServer (_DaxyHttpProxyInterceptor)"]
  ProxyServer --> DaxyServer

  App["DaxyApplication"] <-->|"WebSocket: 5433 (JSON-RPC)"| DaxyServer

  subgraph DaxyServer["DaxyServer"]
    direction TB
    Interceptors["InterceptorRepository"]
    Variables["VariableRepository"]
    Persistence["PersistenceRepository (YAML + fs watch)"]
  end

  DaxyServer -->|"Notifications / Replay"| Gui["DaxyGui / DaxyHeadless"]
```

### Peers

Clients connect to the WebSocket server and invoke the `attach` RPC method with an `AttachType`:

- **`DaxyApplication` (`application`)**: The proxied application. It sends `proxy` RPC requests to the server. If a request is not short-circuited by a request interceptor, the server forwards it back to the application via `onExecute` and then runs response interceptors. If no application is connected, `proxy` calls fail with `RpcErrorCode.noApplicationConnected`.
- **`DaxyGui` (`gui`)**: The operator-facing GUI. On attach, the server replays all persisted collections (`interceptor`, `variable`, `ignore`). The GUI receives `onRequest`, `onResponse`, `intercepted`, `onPersistenceChanged`, and `onTransientVariablesChanged` notifications, and can invoke `evaluateExpression`, `persist`, and `testInterceptors`.
- **`DaxyHeadless` (`headless`)**: Observer clients (multiple can be connected simultaneously alongside a GUI). They receive all server notifications and initial persistence replays, but are never queried for interactive responses.

---

## Quick Start

### 1. Generate and Install the CA Certificate

HTTPS MITM interception requires a local Certificate Authority (CA) stored in `config.yaml` and trusted by your OS:

```bash
# Generate a CA certificate and private key into config.yaml
dart run daxy_server:cert generate

# Or generate (if missing) and install the CA into the OS trust store
dart run daxy_server:cert install
```

Options for `cert`:

| Option                               | Description                       | Default                                       |
| ------------------------------------ | --------------------------------- | --------------------------------------------- |
| `--config`                           | Path to `config.yaml`             | `$HOME/.daxy/config.yaml` (`.` in debug mode) |
| `--subject`                          | Subject DN for the CA certificate | `CertificateAuthority.defaultSubject`         |
| `--key-size` (`--keySize`)           | RSA key size in bits              | `CertificateAuthority.defaultKeySize`         |
| `--validity-days` (`--validityDays`) | Certificate validity in days      | `CertificateAuthority.defaultValidityDays`    |
| `-h`, `--help`                       | Print usage and exit              | —                                             |

### 2. Start the Server

```bash
dart run daxy_server:serve
```

Options for `serve`:

| Option         | Description                                              | Default                                       |
| -------------- | -------------------------------------------------------- | --------------------------------------------- |
| `--config`     | Path to `config.yaml` (created automatically if missing) | `$HOME/.daxy/config.yaml` (`.` in debug mode) |
| `--data`       | Directory where persisted YAML collections are stored    | `$HOME/.daxy/data` (`./data` in debug mode)   |
| `-h`, `--help` | Print usage and exit                                     | —                                             |

---

## Configuration

`ServerConfig.loadOrCreate` reads `config.yaml` (or creates one with defaults on first launch):

```yaml
ip: 0.0.0.0
logging: INFO
port: 5433
proxyPort: 8888
ca:
  cert: |-
    -----BEGIN CERTIFICATE-----
    ...
    -----END CERTIFICATE-----
  key: |-
    -----BEGIN PRIVATE KEY-----
    ...
    -----END PRIVATE KEY-----
ignore:
  - ^https://analytics\.example\.com/
  - url: ^https://api\.example\.com/health$
    method: GET
record:
  - ^https://api\.example\.com/
  - url: ^https://auth\.example\.com/
    method: POST|PUT
```

- `ip`: Address reported in startup logs (the WebSocket server binds to `0.0.0.0`).
- `logging`: `package:logging` level name (`INFO` by default; `FINEST` in debug mode).
- `port`: WebSocket server port (default `5433`).
- `proxyPort`: HTTP/HTTPS proxy port (default `8888`).
- `ca`: PEM-encoded `cert` and `key` used by the HTTPS proxy.
- `ignore`: Optional list of filter rules (`RequestFilterRule`) for requests that should not be logged or sent to attached GUI/headless clients (interceptors still run). Each rule can be a URL `RegExp` string or a map with `url` (`RegExp`) and/or `method` (case-insensitive `RegExp`).
- `record`: Optional allowlist of filter rules (`RequestFilterRule`) using the same format as `ignore`. When non-empty, only requests matching at least one `record` rule (and not matched by `ignore`) are logged and sent to attached clients.

---

## Persistence & Data Directory

`PersistenceRepository` stores each record as `<data>/<collection>/<id>.yaml` and watches each collection directory for external edits, automatically reloading and notifying connected clients:

- `data/interceptor/*.yaml` — `ProxyInterceptor` definitions.
- `data/variable/*.yaml` — Persisted standard variables (merged into template evaluation).
- `data/ignore/*.yaml` — Ignore patterns (forwarded to GUI clients; the server still processes all requests).

---

## Interceptors

Interceptors are defined as `ProxyInterceptor` records (either created via the GUI or saved as YAML files in `data/interceptor/`).

### How Matching Works

For each request (and response), `InterceptorRepository` sorts interceptors via `ProxyInterceptor.compareTo` (by `plugin`, then `interceptorName`, then `uri`, case-insensitive) and applies the **first** matching interceptor:

1. **`enabled`**: Must be `true` (ignored only when testing via the GUI's `testInterceptors` RPC).
2. **`uri`**: Matched against `request.uri.toString()` as an exact string or `RegExp`.
3. **`plugin`**: Matched against `request.plugin` (e.g., `http`) as a `RegExp`.
4. **`on`**:
   - `request` — Evaluated during the request phase before forwarding to the upstream/application.
   - `response` — Evaluated during the response phase once a response is available.
5. **`conditions`**: All `InterceptorCondition` entries must match:
   - `contextPath`: Evaluated as a template expression against `InterceptorContext` (automatically wrapped in `${...}` if it does not already start with `${`).
   - `criteria`: If it starts with `${`, evaluated as a template expression with `value` set to the resolved (and JSON-decoded, if valid JSON) `contextPath` value, expecting `true` or `"true"`. Otherwise, matched as a `RegExp` against the resolved value.
6. **`responder`**:
   - `respondTo: request` — Rewrites the request's `context` before forwarding.
   - `respondTo: response` — On an `on: request` interceptor, **short-circuits** the request and returns a synthesized response immediately without calling the upstream/application. On an `on: response` interceptor, **rewrites** the upstream/application response.
   - `delay` — Optional delay in milliseconds before returning.

### Template Context & Variables

Template expressions in `conditions`, `responder.context`, and `variables` have access to:

| Key                | Description                                                                                    |
| ------------------ | ---------------------------------------------------------------------------------------------- |
| `method`           | HTTP method string (e.g., `GET`, `POST`)                                                       |
| `uri`              | Request URI string                                                                             |
| `request`          | Full request context map (`headers`, `body`, etc.)                                             |
| `requestBody`      | JSON-decoded request body (when valid JSON)                                                    |
| `response`         | Full response context map (`status`, `headers`, `body`, etc.) or `null`                        |
| `responseBody`     | JSON-decoded response body (when valid JSON) or `null`                                         |
| `vars`             | Effective variables (`standard` persisted variables overlaid by `transient` runtime variables) |
| `File(path)`       | Built-in helper from `DefaultTemplateContext` returning a `File`                               |
| `stringify(input)` | Built-in helper that JSON-encodes maps/lists and escapes quotes                                |
| `uuid()`           | Built-in helper returning a new v4 UUID string                                                 |

---

### Request Interceptor Example (Rewrite Request)

Matches `POST` requests to `https://api.example.com/v1/items`, injects an authorization header using a variable, and forwards the modified request upstream:

```yaml
id: 11111111-1111-4111-8111-111111111111
interceptorName: Inject Auth Header
description: Adds a Bearer token from variables to outgoing POST requests.
enabled: true
on: request
plugin: http
uri: ^https://api\.example\.com/v1/items$
conditions:
  - id: 22222222-2222-4222-8222-222222222222
    contextPath: method
    criteria: ^POST$
responder:
  id: 33333333-3333-4333-8333-333333333333
  respondTo: request
  delay: 0
  context:
    headers:
      authorization: "Bearer ${vars['apiToken']}"
      content-type: application/json
variables: {}
```

### Request Interceptor Example (Short-Circuit Mock Response)

Matches `GET` requests to `https://jsonplaceholder.typicode.com/posts/` and immediately returns a mock `200` JSON response (`responder.respondTo: response` on an `on: request` interceptor) without contacting the upstream server:

```yaml
id: 9a7fed1f-2062-4cac-88dd-b37c4a58f30b
interceptorName: Mock Posts List
description: Returns a static JSON array for GET /posts/.
enabled: true
on: request
plugin: http
uri: https://jsonplaceholder.typicode.com/posts/
conditions:
  - id: 7c9bf243-dce4-47e4-842c-2fe4d4185a88
    contextPath: method
    criteria: GET
responder:
  id: c32f2aad-45d3-4d91-bcfa-b0fc32cd8ace
  respondTo: response
  delay: 0
  context:
    status: 200
    headers:
      content-type: application/json; charset=utf-8
    body: |-
      [
        {
          "userId": 1,
          "id": 1,
          "title": "Mocked Post",
          "body": "Returned directly by daxy_server"
        }
      ]
variables: {}
```

### Response Interceptor Example (Modify Response & Set Transient Variables)

Matches responses from `https://api.example.com/v1/auth/login` where the upstream returned status `200`, rewrites the response body/headers, and stores the returned token in a transient variable (`vars['authToken']`) for subsequent requests:

```yaml
id: 44444444-4444-4444-8444-444444444444
interceptorName: Rewrite Login & Capture Token
description: Overrides login response and saves token into transient variables.
enabled: true
on: response
plugin: http
uri: ^https://api\.example\.com/v1/auth/login$
conditions:
  - id: 55555555-5555-4555-8555-555555555555
    contextPath: response['status']
    criteria: "${value == 200}"
responder:
  id: 66666666-6666-4666-8666-666666666666
  respondTo: response
  delay: 150
  context:
    status: 200
    headers:
      content-type: application/json
      x-daxy-intercepted: "true"
    body: |-
      {
        "token": "${responseBody['token']}",
        "intercepted": true
      }
variables:
  authToken: "${responseBody['token']}"
```

---

## Programmatic Usage

You can embed `DaxyServer` directly in Dart code:

```dart
import 'dart:io';

import 'package:daxy_http_proxy/daxy_http_proxy.dart';
import 'package:daxy_server/daxy_server.dart';
import 'package:daxy_server/src/model/template_context.dart';
import 'package:io_ext/io_ext.dart';
import 'package:logging/logging.dart';

Future<void> main() async {
  final ca = CertificateAuthority.generate();

  final server = DaxyServer(
    intersceptorFactory: () =>
        InterceptorRepository(templateContext: DefaultTemplateContext()),
    loggingService: LoggingService(level: Level.INFO),
    persistenceFactory: ({required PersistenceChanged onChanged}) =>
        PersistenceRepository(
          onChanged: onChanged,
          root: fs.directory('./data'),
        ),
    variableFactory: () => VariableRepository(),
  );

  await server.serve(
    address: InternetAddress.anyIPv4,
    ca: ca,
    port: 5433,
    proxyPort: 8888, // Pass null to disable the HTTP/HTTPS proxy
  );
}
```
