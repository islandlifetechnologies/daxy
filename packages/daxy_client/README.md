# daxy_client

![Daxy Icon](https://raw.githubusercontent.com/islandlifetechnologies/daxy/main/packages/daxy/assets_src/icon.png)

See the [Daxy Documentation](../../documentation/README.md) for guides on expressions, protocols, and observer clients.

<!-- START doctoc -->

**Table of Contents**

- [Introduction](#introduction)
- [Usage](#usage)
  - [With a Plugin (Recommended)](#with-a-plugin-recommended)
  - [Direct Usage (`DaxyClient`)](#direct-usage-daxyclient)
- [API Overview](#api-overview)
  - [`DaxyClient` Options](#daxyclient-options)
  - [Methods](#methods)

<!-- END doctoc -->

---

## Introduction

`daxy_client` provides `DaxyClient`, the application-side WebSocket JSON-RPC 2.0 client that bridges an application to [`daxy_server`](../daxy_server/README.md).

When an application routes a request through `DaxyClient.proxy(...)`, `daxy_server` evaluates any matching request/response interceptors and notifies attached GUI/headless observers. If a request is not short-circuited by an interceptor, `daxy_server` calls back into the application via the `onExecute` RPC method so the application performs the live call and returns the response.

---

## Usage

### With a Plugin (Recommended)

For standard HTTP traffic, pair `DaxyClient` with [`daxy_plugin_http`](../daxy_plugin_http/README.md):

```dart
import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_plugin_http/daxy_plugin_http.dart' as http_plugin;

void main() async {
  final daxy = DaxyClient(application: 'my-app')..connect();
  final http = http_plugin.ProxiedClient(client: daxy);

  final response = await http.get(
    Uri.parse('https://jsonplaceholder.typicode.com/posts/1'),
  );
  print(response.body);

  await daxy.disconnect();
}
```

### Direct Usage (`DaxyClient`)

You can also use `DaxyClient.proxy` directly for custom protocols or plugins:

```dart
import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_common/daxy_common.dart';

Future<void> main() async {
  final client = DaxyClient(
    application: 'custom-app',
    uri: Uri.parse('ws://localhost:5433'),
  )..connect();

  final request = DaxyProxyEntry(
    context: {
      'headers': <String, String>{},
      'body': '{"hello":"world"}',
    },
    method: 'POST',
    plugin: 'http',
    uri: Uri.parse('https://api.example.com/v1/items'),
  );

  final response = await client.proxy(
    request: request,
    onExecute: () async {
      // Perform the live operation when no interceptor short-circuits it.
      return DaxyProxyEntry.fromRequest(request).copyWith(
        context: {'status': 200, 'body': '{"ok":true}'},
      );
    },
  );

  print(response.context);
  await client.disconnect();
}
```

---

## API Overview

### `DaxyClient` Options

| Parameter       | Type       | Default                     | Description                                                                   |
| --------------- | ---------- | --------------------------- | ----------------------------------------------------------------------------- |
| `application`   | `String`   | `'<unknown>'`               | Name reported to `daxy_server` when attaching (`AttachType.application`).     |
| `uri`           | `Uri?`     | `ws://localhost:5433`       | WebSocket endpoint of `daxy_server`.                                          |
| `reconnectTime` | `Duration` | `Duration(seconds: 1)`      | Delay before retrying after a dropped connection.                             |
| `logger`        | `Logger?`  | `Logger('DaxyClient')`      | Optional logger for connection diagnostics.                                   |

### Methods

- **`connect()`**: Opens the WebSocket connection, registers the `onExecute` RPC handler, attaches with `AttachType.application` (replacing any previously attached application on the server), and automatically reconnects on disconnect until `disconnect()` is called.
- **`proxy({required onExecute, required request})`**: Registers `onExecute` under `request.id`, sends a `proxy` RPC request to `daxy_server`, and returns the resulting `DaxyProxyEntry`.
- **`disconnect()`**: Stops the reconnection loop, clears any pending `onExecute` callbacks, and closes the WebSocket peer.
