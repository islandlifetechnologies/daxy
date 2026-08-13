import 'dart:collection';

import 'package:daxy/src/core/model/stream_notifier.dart';
import 'package:daxy_common/daxy_common.dart';

class VariableRepository extends StreamNotifier<VariableType> {
  VariableRepository();

  final Map<String, dynamic> _standardVariables = SplayTreeMap<String, dynamic>(
    (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
  );

  final Map<String, dynamic> _transientVariables =
      SplayTreeMap<String, dynamic>(
        (a, b) => a.toLowerCase().compareTo(b.toLowerCase()),
      );

  Map<String, dynamic> get standard => Map.unmodifiable(_standardVariables);
  Map<String, dynamic> get transient => Map.unmodifiable(_transientVariables);

  Map<String, dynamic> get variables =>
      Map.unmodifiable({..._standardVariables, ..._transientVariables});

  void clear(VariableType type) {
    _variables(type).clear();
    notifyListeners(type);
  }

  void setAll(VariableType type, Map<String, dynamic> vars) {
    _variables(type)
      ..clear()
      ..addAll(vars);
    notifyListeners(type);
  }

  Map<String, dynamic> _variables(VariableType type) {
    switch (type) {
      case VariableType.standard:
        return _standardVariables;
      case VariableType.transient:
        return _transientVariables;
    }
  }
}
