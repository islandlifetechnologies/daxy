// ignore_for_file: avoid_print

import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_plugin_http/daxy_plugin_http.dart' as plugin;
import 'package:logging/logging.dart';

/// A small runnable example that drives real HTTP traffic through a
/// [plugin.ProxiedClient].
///
/// It connects a [DaxyClient] to the Daxy server, wraps it in a
/// [plugin.ProxiedClient], and repeatedly calls a handful of public APIs so
/// that Daxy interceptors can observe (or rewrite) each request and response.
void main() async {
  // Route every log record to stdout, including errors and stack traces.
  Logger.root.level = Level.ALL;
  Logger.root.onRecord.listen((record) {
    print(
      '${record.time}: [${record.level.name}]: [${record.loggerName}]: ${record.message}',
    );

    final error = record.error;
    final stack = record.stackTrace;
    if (error != null) {
      print(error.toString());
    }
    if (stack != null) {
      print(stack.toString());
    }
  });
  final logger = Logger('main');

  // Connect a client to the Daxy server.  `connect` runs in the background and
  // keeps reconnecting on its own, so it is intentionally not awaited.
  final client = DaxyClient(uri: Uri.parse('ws://localhost:5433'));
  client.connect();

  // Wrap the client so ordinary `package:http` calls are sent through Daxy.
  final http = plugin.ProxiedClient(client: client);

  // A rotating set of public APIs to exercise the proxy against.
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

  // Loop forever, calling each endpoint in turn and pausing between requests
  // so the traffic is easy to watch in the Daxy GUI.
  while (true) {
    for (final uri in uris) {
      logger.info('Calling: $uri');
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
