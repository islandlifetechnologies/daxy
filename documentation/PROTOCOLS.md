# Protocols

**Table of Contents**

<!-- START doctoc -->

- [Introduction](#introduction)
- [Client Types (`AttachType`)](#client-types-attach_type)
- [Connection & Handshake](#connection--handshake)
  - [Application Connecting](#application-connecting)
  - [GUI & Observer (Headless) Connecting](#gui--observer-headless-connecting)
- [Proxy Protocol](#proxy-protocol)
  - [WebSocket (`DaxyClient`) Proxy Flow](#websocket-daxyclient-proxy-flow)
  - [HTTP/HTTPS MITM Proxy Flow](#httphttps-mitm-proxy-flow)
- [Creating an Observer Client (`headless`)](#creating-an-observer-client-headless)
- [RPC Reference](#rpc-reference)
  - [RPC Methods (Request / Response)](#rpc-methods-request--response)
  - [RPC Notifications (Fire-and-Forget)](#rpc-notifications-fire-and-forget)
  - [RPC Error Codes (`RpcErrorCode`)](#rpc-error-codes-rpcerrorcode)

<!-- END doctoc -->

---

## Introduction

Daxy coordinates traffic between proxied applications, operator UIs, and observer tools over a **JSON-RPC 2.0 WebSocket server** (default port `5433`) hosted by [`daxy_server`](../packages/daxy_server/), and optionally an **HTTP/HTTPS MITM proxy** (default port `8888`) powered by [`daxy_http_proxy`](../packages/daxy_http_proxy/).

The processes involved are:

1. **`Daxy Server`** ([`daxy_server`](../packages/daxy_server/)): The central WebSocket/JSON-RPC 2.0 server and optional HTTP/HTTPS MITM proxy. It manages interceptors, variables, and YAML-backed persistence.
2. **`Daxy GUI`** ([`daxy`](../packages/daxy)): The operator-facing Flutter application that inspects traffic, edits interceptors/variables, and tests expressions.
3. **`Application`**: The process whose requests are being proxied, using [`daxy_client`](../packages/daxy_client/) (typically through a plugin such as [`daxy_plugin_http`](../packages/daxy_plugin_http/)). See the [`daxy_plugin_http` example](../packages/daxy_plugin_http/example) for a CLI example.
4. **`Observer (Headless) Client`**: Any number of read-only/observer processes that attach with `AttachType.headless` to receive live traffic, interception, persistence, and transient variable notifications without interfering with the GUI.

---

## Client Types (`AttachType`)

Every WebSocket client identifies itself by calling the `attach` RPC method with an `AttachParams` payload containing an `AttachType`:

| `AttachType`  | Server Peer Class | Concurrency                                      | Capabilities                                                                                 |
| ------------- | ----------------- | ------------------------------------------------ | -------------------------------------------------------------------------------------------- |
| `application` | `DaxyApplication` | Single (attaching a new one replaces the old)    | Sends `proxy` requests; handles `onExecute` callbacks from the server.                       |
| `gui`         | `DaxyGui`         | Single (attaching a new one replaces the old)    | Receives all notifications and persistence replays; can call `evaluateExpression`, `persist`, and `testInterceptors`. |
| `headless`    | `DaxyHeadless`    | Multiple (can run alongside `gui` and each other)| Receives all notifications and initial persistence replays; never queried for interactive responses. |

---

## Connection & Handshake

### Application Connecting

```mermaid
sequenceDiagram
  participant app as Application
  participant server as Daxy Server

  app->>+server: method: attach(AttachParams(type: application, name))
  server-->>-app: AttachParams(type: application, name)
```

### GUI & Observer (Headless) Connecting

When a `gui` or `headless` client attaches, the server replays every `PersistCollection` (`ignore`, `interceptor`, `variable`) via `onPersistenceChanged` notifications with `PersistMode.readAll`:

```mermaid
sequenceDiagram
  participant client as GUI or Headless Observer
  participant server as Daxy Server

  client->>+server: method: attach(AttachParams(type: gui | headless, name))
  server-->>-client: AttachParams(type: gui | headless, name)

  server-->>client: notify: onPersistenceChanged(ignore, readAll, entries)
  server-->>client: notify: onPersistenceChanged(interceptor, readAll, entries)
  server-->>client: notify: onPersistenceChanged(variable, readAll, entries)
```

---

## Proxy Protocol

### WebSocket (`DaxyClient`) Proxy Flow

```mermaid
sequenceDiagram
  participant app as Application
  participant server as Daxy Server
  participant obs as GUI & Headless Observers

  app->>+server: method: proxy(ProxyParams(request))
  server->>server: applyRequestInterceptor(request)
  server-->>obs: notify: onRequest(effectiveRequest)

  opt Request Interceptor Matched
    server-->>obs: notify: intercepted(InterceptedParams(interceptorId, requestId))
  end

  alt Request Interceptor Short-Circuits (respondTo: response)
    server-->>obs: notify: onResponse(shortCircuitResponse)
    opt Interceptor Defines Variables
      server-->>obs: notify: onTransientVariablesChanged(TransientVariablesParams)
    end
    server-->>app: shortCircuitResponse
  else Forward to Application
    server->>+app: method: onExecute(ProxyParams(effectiveRequest))
    app-->>-server: appResponse
    server->>server: applyResponseInterceptor(effectiveRequest, appResponse)
    opt Response Interceptor Matched
      server-->>obs: notify: intercepted(InterceptedParams(interceptorId, requestId))
    end
    server-->>obs: notify: onResponse(finalResponse)
    opt Active Interceptor Defines Variables
      server-->>obs: notify: onTransientVariablesChanged(TransientVariablesParams)
    end
    server-->>-app: finalResponse
  end
```

### HTTP/HTTPS MITM Proxy Flow

When `DaxyServer.serve` is started with a non-null `proxyPort` (default `8888`), `ProxyServer` routes intercepted HTTP/HTTPS requests through the same request-phase and response-phase interceptor pipeline and sends the same `onRequest`, `intercepted`, `onResponse`, and `onTransientVariablesChanged` notifications to all attached `gui` and `headless` clients, without requiring an attached `DaxyApplication`.

---

## Creating an Observer Client (`headless`)

An observer client connects to `DaxyServer` over WebSocket (`ws://<host>:<port>`, default `ws://localhost:5433`), wraps the channel in a `json_rpc_2` `Peer`, registers notification listeners, starts listening, and sends `attach` with `AttachType.headless`.

```dart
import 'package:daxy_common/daxy_common.dart';
import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

Future<void> main() async {
  final socket = WebSocketChannel.connect(Uri.parse('ws://localhost:5433'));
  final peer = Peer(socket.cast<String>());

  // 1. Register notification listeners before (or as) the peer starts listening.
  RpcNotification.onRequest.listen(peer, (DaxyProxyEntry request) {
    print('[REQUEST] ${request.method} ${request.uri}');
  });

  RpcNotification.onResponse.listen(peer, (DaxyProxyEntry response) {
    print('[RESPONSE] ${response.method} ${response.uri} -> ${response.context['status']}');
  });

  RpcNotification.intercepted.listen(peer, (InterceptedParams params) {
    print('[INTERCEPTED] request=${params.requestId} interceptor=${params.interceptorId}');
  });

  RpcNotification.onPersistenceChanged.listen(peer, (PersistenceParams params) {
    print('[PERSISTENCE] collection=${params.collection.name} mode=${params.mode.name}');
  });

  RpcNotification.onTransientVariablesChanged.listen(peer, (TransientVariablesParams params) {
    print('[VARS] ${params.variables}');
  });

  // 2. Start the JSON-RPC message loop.
  final done = peer.listen();

  // 3. Attach as a headless observer client.
  await RpcMethod.attach.send(
    peer,
    AttachParams(name: 'my-observer', type: AttachType.headless),
  );

  // Keep running until the server closes the connection.
  await done;
}
```

> [!NOTE]
> Headless clients are observer-only: `DaxyServer` replays persisted collections to them on connect and broadcasts all `RpcNotification` events to them, but never sends interactive `RpcMethod` requests (such as `requestGui` calls) to them.

---

## RPC Reference

All messages are defined in [`rpc_functions.dart`](../packages/daxy_common/lib/src/rpc/rpc_functions.dart) using `RpcMethod` (expects a response) and `RpcNotification` (fire-and-forget).

### RPC Methods (Request / Response)

| Method               | Direction                | Request Params (`X`)       | Response (`Y`)            | Description |
| -------------------- | ------------------------ | -------------------------- | ------------------------- | ----------- |
| `attach`             | Any Client → Server      | `AttachParams`             | `AttachParams`            | Registers the client's `AttachType` (`application`, `gui`, or `headless`) and optional `name`. For `gui` and `headless`, triggers initial `onPersistenceChanged` replays. |
| `proxy`              | Application → Server     | `ProxyParams`              | `DaxyProxyEntry`          | Submits a request for interception/proxying. Returns either a short-circuited response or the result of `onExecute` after response interception. |
| `onExecute`          | Server → Application     | `ProxyParams`              | `DaxyProxyEntry`          | Instructs the application to execute the (possibly rewritten) request live and return the resulting response entry. |
| `evaluateExpression` | GUI → Server             | `EvaluateExpressionParams` | `EvaluateExpressionParams`| Evaluates a `template_expressions` string against a captured `request` (and optional `response`) using the server's `InterceptorContext`. |
| `persist`            | GUI → Server             | `PersistenceParams`        | `PersistenceParams`       | Writes, reads, or deletes entries in a `PersistCollection` (`ignore`, `interceptor`, `variable`). |
| `testInterceptors`   | GUI → Server             | `TestInterceptorParams`    | `TestInterceptorResponse` | Tests all registered interceptors (`force: true`, ignoring `enabled`) against a `request`/`response` and returns per-interceptor mismatch reasons. |

### RPC Notifications (Fire-and-Forget)

All notifications are sent by `DaxyServer` to the attached `DaxyGui` (if any) and **all** attached `DaxyHeadless` clients:

| Notification                  | Payload (`X`)              | Description |
| ----------------------------- | -------------------------- | ----------- |
| `onRequest`                   | `DaxyProxyEntry`           | Emitted during the request phase with the effective request (after any request-side rewrite). |
| `onResponse`                  | `DaxyProxyEntry`           | Emitted during the response phase with the final response (short-circuited or upstream/application, after any response-side rewrite), with `id` matched to `originalRequest.id`. |
| `intercepted`                 | `InterceptedParams`        | Emitted when a request or response matches an interceptor, carrying `interceptorId` and `requestId`. |
| `onPersistenceChanged`        | `PersistenceParams`        | Emitted on `gui`/`headless` attach (for each `PersistCollection` with `PersistMode.readAll`) and whenever persisted files change on disk or via `persist`. |
| `onTransientVariablesChanged` | `TransientVariablesParams` | Emitted when a matched interceptor evaluates `variables`, carrying the updated transient `variables` map. |

### RPC Error Codes (`RpcErrorCode`)

Defined in [`rpc_error_code.dart`](../packages/daxy_common/lib/src/rpc/rpc_error_code.dart):

- `failedExecute`: The application threw while executing the live call.
- `noApplicationConnected`: A `proxy` call required live execution (`_application?.peer == null`), but no application was attached.
- `noExecuteForIndex`: No `onExecute` callback was registered on the `DaxyClient` for the requested `DaxyProxyEntry.id`.
- `noResponseFromApplication`: The application did not produce a response.
- `notImplemented`: The requested RPC operation is not implemented by the receiving side.
