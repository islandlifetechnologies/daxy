import 'dart:async';
import 'dart:io';

import 'package:daxy_common/daxy_common.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

typedef PersistenceChanged =
    void Function(PersistCollection colletion, Map<String, dynamic> entries);

typedef PersistenceFactory =
    PersistenceRepository Function({required PersistenceChanged onChanged});

class PersistenceRepository {
  PersistenceRepository({required this._onChanged, required this.root});

  static final _logger = Logger('PersistenceRepository');

  final Directory root;

  final PersistenceChanged _onChanged;
  final _subscriptions = <StreamSubscription>[];

  var _batching = false;

  /// Deletes an individual record within a [collection].
  Future<void> delete({
    required PersistCollection collection,
    required String id,
  }) async {
    _logger.fine('delete(${collection.name}, $id)');
    final file = File('${root.path}/${collection.name}/$id.yaml');

    if (file.existsSync()) {
      file.deleteSync();
    }
  }

  /// Deletes all records within a [collection].
  Future<void> deleteAll({required PersistCollection collection}) async {
    _logger.fine('deleteAll(${collection.name})');
    try {
      _batching = true;
      Directory(
        '${root.path}/${collection.name}',
      ).listSync().whereType<File>().forEach((file) => file.deleteSync());
    } finally {
      _batching = false;
    }
  }

  Future<void> dispose() async {
    for (final sub in _subscriptions) {
      // ignore: unawaited_futures
      sub.cancel();
    }
    _subscriptions.clear();
  }

  Future<void> initialize() async {
    for (final sub in _subscriptions) {
      // ignore: unawaited_futures
      sub.cancel();
    }
    _subscriptions.clear();

    if (!root.existsSync()) {
      root.createSync(recursive: true);
    }

    for (final p in PersistCollection.values) {
      final dir = Directory('${root.path}/${p.name}');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }

      _subscriptions.add(dir.watch(recursive: true).listen((_) => _reload(p)));
    }
  }

  Future<dynamic> persist({required PersistenceParams params}) async {
    switch (params.mode) {
      case PersistMode.delete:
        await delete(collection: params.collection, id: params.key!);
        break;
      case PersistMode.deleteAll:
        await deleteAll(collection: params.collection);
        break;
      case PersistMode.read:
        return read(collection: params.collection, id: params.key!);
      case PersistMode.readAll:
        return readAll(collection: params.collection);
      case PersistMode.write:
        return write(
          collection: params.collection,
          id: params.key!,
          value: params.value!,
        );
    }
  }

  /// Reads a single record within a [collection].
  Future<Map<String, dynamic>?> read({
    required PersistCollection collection,
    required String id,
  }) async {
    _logger.fine('read(${collection.name}, $id)');
    final file = File('${root.path}/${collection.name}/$id.yaml');
    if (file.existsSync()) {
      try {
        final data = yaon.parse(await file.readAsString());

        return data;
      } catch (e) {
        _logger.severe('Error loading file: ${file.path}\n$e');
      }
    }

    return null;
  }

  /// Reads all records within a [collection].
  Future<dynamic> readAll({required PersistCollection collection}) {
    _logger.fine('readAll(${collection.name})');

    return _reload(collection, force: true);
  }

  /// Writes a single record to a [collection].
  Future<void> write({
    required PersistCollection collection,
    required String id,
    required dynamic value,
  }) async {
    _logger.fine('write(${collection.name}, $id)');
    final file = File('${root.path}/${collection.name}/$id.yaml');
    if (!file.existsSync()) {
      file.createSync(recursive: true);
    }

    await file.writeAsString(
      YamlWriter(allowUnquotedStrings: true).write(value),
    );
  }

  Future<Map<String, dynamic>> _reload(
    PersistCollection collection, {
    bool force = false,
  }) async {
    final records = <String, dynamic>{};
    if (!_batching || force) {
      final files = Directory(
        '${root.path}/${collection.name}',
      ).listSync().whereType<File>();

      for (final file in files) {
        try {
          final id = basenameWithoutExtension(file.path);
          final data = yaon.parse(await file.readAsString());

          records[id] = data;
        } catch (e) {
          _logger.severe('Error loading file: ${file.path}\n$e');
        }
      }
    }

    _onChanged(collection, records);
    return records;
  }
}
