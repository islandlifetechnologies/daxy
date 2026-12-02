import 'dart:collection';

import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy_common/daxy_common.dart';

/// The GUI-side store of variables, split into two namespaces.
///
/// [standardVariables] are user-edited and persisted by the server, while
/// [transientVariables] are produced by interceptors and lost on shutdown.  A
/// `SplayTreeMap` keeps each namespace sorted case-insensitively by key.
class VariableRepository() extends StreamNotifier<VariableType> {
  /// User-edited, persisted variables, keyed case-insensitively.
  final Map<String, dynamic> _standardVariables = SplayTreeMap<String, dynamic>(
    (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
  );

  /// Interceptor-produced variables, keyed case-insensitively.
  final Map<String, dynamic> _transientVariables =
      SplayTreeMap<String, dynamic>(
        (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
      );

  /// An unmodifiable view of the standard variables.
  Map<String, dynamic> get standard => Map.unmodifiable(_standardVariables);

  /// An unmodifiable view of the transient variables.
  Map<String, dynamic> get transient => Map.unmodifiable(_transientVariables);

  /// An unmodifiable view merging standard and transient variables, with
  /// transient entries taking precedence on a key collision.
  Map<String, dynamic> get variables =>
      Map.unmodifiable({..._standardVariables, ..._transientVariables});

  /// Removes all variables of the given [type] and notifies listeners.
  void clear(VariableType type) {
    _variables(type).clear();
    notifyListeners(type);
  }

  /// Replaces all variables of the given [type] with [vars] and notifies
  /// listeners.
  void setAll(VariableType type, Map<String, dynamic> vars) {
    _variables(type)
      ..clear()
      ..addAll(vars);
    notifyListeners(type);
  }

  /// Returns the backing map for the given [type].
  Map<String, dynamic> _variables(VariableType type) {
    switch (type) {
      case VariableType.standard:
        return _standardVariables;
      case VariableType.transient:
        return _transientVariables;
    }
  }
}
