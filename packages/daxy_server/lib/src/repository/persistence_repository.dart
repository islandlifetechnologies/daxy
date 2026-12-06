import 'dart:async';

import 'package:daxy_common/daxy_common.dart';
import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

/// Notifies a listener that a [PersistCollection] changed, passing the freshly
/// read [entries].
typedef PersistenceChanged = void Function(
  PersistCollection colletion,
  Map<String, dynamic> entries,
);

/// Factory that builds a [PersistenceRepository] wired to an [onChanged] hook.
typedef PersistenceFactory = PersistenceRepository Function({
  required PersistenceChanged onChanged,
});

/// Reads and writes persisted interceptors and variables as YAML files under a
/// [root] directory.
///
/// Each [PersistCollection] lives in its own subdirectory, with one `.yaml` file
/// per record (named by id). Disk changes are watched and reloaded via
/// [_reload], which notifies [_onChanged].
class PersistenceRepository({
  @visibleForTesting final FileSystem _fs = const LocalFileSystem(),

  /// Notified whenever a collection is reloaded.
  required final PersistenceChanged _onChanged,

  /// The directory that holds the per-collection subdirectories.
  required final Directory root,
}) {
  static final _logger = Logger('PersistenceRepository');

  final _subscriptions = <StreamSubscription>[];

  /// True while a bulk delete is running so the resulting file-watch events do
  /// not each trigger a separate reload.
  var _batching = false;

  /// Deletes an individual record within a [collection].
  Future<void> delete({
    required PersistCollection collection,
    required String id,
  }) async {
    _logger.fine('delete(${collection.name}, $id)');
    final file = _fs.file('${root.path}/${collection.name}/$id.yaml');

    if (file.existsSync()) {
      file.deleteSync();
    }
  }

  /// Deletes all records within a [collection].
  Future<void> deleteAll({required PersistCollection collection}) async {
    _logger.fine('deleteAll(${collection.name})');
    try {
      _batching = true;
      _fs
          .directory('${root.path}/${collection.name}')
          .listSync()
          .whereType<File>()
          .forEach((file) => file.deleteSync());
    } finally {
      _batching = false;
    }
  }

  /// Cancels all file-watch subscriptions.
  Future<void> dispose() async {
    for (final sub in _subscriptions) {
      // ignore: unawaited_futures
      sub.cancel();
    }
    _subscriptions.clear();
  }

  /// Ensures the [root] and per-collection directories exist and starts watching
  /// each directory for changes, which are reloaded via [_reload].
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
      final dir = _fs.directory('${root.path}/${p.name}');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }

      _subscriptions.add(dir.watch(recursive: true).listen((_) => _reload(p)));
    }
  }

  /// Dispatches a [PersistenceParams] operation to the matching read/write
  /// method, returning that method's result.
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
    final file = _fs.file('${root.path}/${collection.name}/$id.yaml');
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
    final file = _fs.file('${root.path}/${collection.name}/$id.yaml');
    if (!file.existsSync()) {
      file.createSync(recursive: true);
    }

    await file.writeAsString(
      YamlWriter(allowUnquotedStrings: true).write(value),
    );
  }

  /// Loads every record in a [collection] from disk and notifies [_onChanged].
  ///
  /// When [_batching] is set, the load is skipped (the map is left empty) to
  /// avoid a flood of notifications during a bulk delete, unless [force] is set.
  Future<Map<String, dynamic>> _reload(
    PersistCollection collection, {
    bool force = false,
  }) async {
    final records = <String, dynamic>{};
    if (!_batching || force) {
      final files = _fs
          .directory('${root.path}/${collection.name}')
          .listSync()
          .whereType<File>();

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
