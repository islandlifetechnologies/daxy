# daxy

![Daxy Icon](packages/daxy/assets_src/icon.png)

See the [Daxy Documentation](./documentation/README.md) for guides on expressions, protocols, and observer clients.

## Table of Contents

<!-- START doctoc generated TOC please keep comment here to allow auto update -->
<!-- DON'T EDIT THIS SECTION, INSTEAD RE-RUN doctoc TO UPDATE -->

...

<!-- END doctoc generated TOC please keep comment here to allow auto update -->

## Introduction

Daxy is a set of Dart / Flutter packages that provide a server that can function as a standalone mock server as well as provide the data in realtime to a GUI client for easier usage and manipulation.

---

## Quick Start Guide

Construct the proxied version of your clients. Utilize your preferred mechanism to inject the proxied version into the application. This example uses the [daxy_plugin_http](./packages/daxy_plugin_http).

```dart
// ignore_for_file: avoid_print

import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_plugin_http/daxy_plugin_http.dart' as http_plugin;
import 'package:logging/logging.dart';

void main() async {
  // Create the client and connect to the server.
  final client = DaxyClient();
  client.connect();

  // Create a proxied version of a HTTP Client.
  final http = http_plugin.ProxiedClient(client: client);

  final uris = [
    'https://jsonplaceholder.typicode.com/todos/',
    'https://jsonplaceholder.typicode.com/comments/',
    'https://jsonplaceholder.typicode.com/albums/',
    'https://jsonplaceholder.typicode.com/photos/',
    'https://jsonplaceholder.typicode.com/posts/',
    'https://jsonplaceholder.typicode.com/users/',
    'https://api.restful-api.dev/objects',
    'https://www.freepublicapis.com/api/random',
    'https://www.freepublicapis.com/api/apis/275',
    'https://freepublicapis.com/api/apis?sort=best&limit=20',
  ];

  while (true) {
    for (final uri in uris) {
      print('Calling: $uri');
      try {
        final res = await http.get(Uri.parse(uri));
        logger.info('[${res.statusCode}]: ${uri.toString()}');
      } catch (e, stack) {
        print('Error!\n$e\n$stack');
      }

      await Future.delayed(const Duration(milliseconds: 3000));
    }
  }
}
```

Whenever the `http` client is utilized to make any call, the `ProxiedClient` will redirect that call to the server. The server may manipulate the request or response before it is finally returned back.

---

<!-- Links -->

[dio]: https://pub.dev/packages/dio
[Json Path]: https://pub.dev/packages/template_expressions#jsonpath
[json_serializable]: https://pub.dev/packages/json_serializable
[mirrors]: https://api.dart.dev/stable/3.4.0/dart-mirrors/dart-mirrors-library.html
[One More Thing]: #one-more-thing
[plugin architecture]: #plugin-architecture
[provider]: https://pub.dev/packages/provider
[reflectable]: https://pub.dev/packages/reflectable
[regular expressions]: https://regex101.com/
[Standard Expression Syntax]: https://pub.dev/packages/template_expressions#standardexpressionsyntax
[template_expressions]: https://pub.dev/packages/template_expressions