import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

class TemplateContext extends MapBase<String, dynamic> {
  const TemplateContext(this._context);

  final Map<String, dynamic> _context;

  @override
  dynamic operator [](Object? key) => _context[key];

  @override
  void operator []=(String key, value) => _context[key] = value;

  @override
  void clear() => _context.clear();

  @override
  Iterable<String> get keys => _context.keys;

  @override
  void remove(Object? key) => _context.remove(key);
}

class DefaultTemplateContext extends TemplateContext {
  DefaultTemplateContext({Map<String, dynamic> context = const {}})
    : super({..._kDefaultContext, ...context});

  static final _kDefaultContext = {
    'File': (String path) => File(path),
    'stringify': _stringify,
    'uuid': () => const Uuid().v4(),
  };

  static String _stringify(String input) {
    if (input is Map || input is List) {
      input = json.encode(input);
    }

    input = input.replaceAll('"', '\\"');

    return input;
  }
}
