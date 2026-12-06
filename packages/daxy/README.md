# daxy

![Daxy Icon](https://raw.githubusercontent.com/islandlifetechnologies/daxy/main/packages/daxy/assets_src/icon.png)

See the [Daxy Documentation](../../documentation/README.md) for guides on expressions, protocols, and observer clients.

A Flutter GUI application for inspecting, intercepting, and debugging traffic managed by [`daxy_server`](https://pub.dev/packages/daxy_server).

> [!NOTE]
> `daxy` is the operator-facing GUI client for [`daxy_server`](https://pub.dev/packages/daxy_server). You will need a running `daxy_server` instance for `daxy` to connect to. See the [`daxy_server` documentation](https://pub.dev/packages/daxy_server) for server setup, CA certificate installation, and configuration details.

---

## Capabilities with `daxy_server`

`daxy` connects to [`daxy_server`](https://pub.dev/packages/daxy_server) over WebSocket (default `ws://localhost:5433`) via JSON-RPC 2.0 and provides:

- **Live Request & Response Inspection (`Proxy` tab)** — Stream real-time requests and responses from connected applications and the HTTP/HTTPS proxy, inspect request/response contexts, and see which interceptor matched.
- **Interceptor Management (`Interceptors` tab)** — Create, edit, enable/disable, and persist `ProxyInterceptor` rules on `daxy_server` for request rewriting, short-circuit mock responses, response modification, and configurable delays.
- **Interceptor Testing & Expression Evaluation** — Test interceptor matching and evaluate template expressions directly against `daxy_server`.
- **Variables** — Manage persisted standard variables and observe live transient variables updated at runtime by interceptors.
- **Ignore Patterns** — Persist ignore patterns on `daxy_server` to filter noisy traffic out of the GUI view.
- **Logs (`Logs` tab)** — View diagnostic logs from the application and server session.

---

## Getting Started

1. Start [`daxy_server`](https://pub.dev/packages/daxy_server) (default WebSocket port `5433`).
2. Launch `daxy`:

```bash
flutter run
```

By default, `daxy` automatically connects (and reconnects) to `ws://localhost:5433` and replays persisted interceptors, variables, and ignore patterns from `daxy_server`.
