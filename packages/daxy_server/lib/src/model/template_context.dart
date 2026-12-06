import 'dart:collection';
import 'dart:convert';

import 'package:io_ext/io_ext.dart';
import 'package:uuid/uuid.dart';

/// A wrapper around a `Map<String, dynamic>` used as the context that template
/// expressions are evaluated against.
///
/// It delegates every operation to the backing [_context] map, letting callers
/// pass a fixed map in while the class still exposes the full `Map` interface.
class const TemplateContext(
  /// The backing map that all reads and writes are delegated to.
  final Map<String, dynamic> _context,
) extends MapBase<String, dynamic> {
  @override
  dynamic operator [](Object? key) => _context[key];

  @override
  void operator []=(String key, value) => _context[key] = value;

  @override
  Iterable<String> get keys => _context.keys;

  @override
  void clear() => _context.clear();

  @override
  void remove(Object? key) => _context.remove(key);
}

/// The default [TemplateContext] used by the server.
///
/// It seeds the context with a handful of built-in helpers (`File`, `stringify`,
/// `uuid`) and layers any caller-supplied [context] on top.
class DefaultTemplateContext({Map<String, dynamic> context = const {}})
    extends TemplateContext {
  this : super({..._kDefaultContext, ...context});

  /// Built-in helpers exposed to every template evaluation.
  static final _kDefaultContext = {
    'File': (String path) => fs.file(path),
    'stringify': _stringify,
    'uuid': () => const Uuid().v4(),
  };

  /// Renders [input] as an escaped string suitable for embedding in a template.
  static String _stringify(String input) {
    // Encode complex values to their JSON string form before escaping.
    if (input is Map || input is List) {
      input = json.encode(input);
    }

    input = input.replaceAll('"', '\\"');

    return input;
  }
}
