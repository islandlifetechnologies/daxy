// ignore_for_file: avoid_print

import 'package:daxy_client/daxy_client.dart';
import 'package:daxy_plugin_http/daxy_plugin_http.dart' as plugin;
import 'package:logging/logging.dart';

void main() async {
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

  final client = DaxyClient(uri: Uri.parse('ws://localhost:5433'));
  client.connect();

  final http = plugin.ProxiedClient(client: client);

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
