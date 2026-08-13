typedef VariableFactory = VariableRepository Function();

class VariableRepository {
  final Map<String, dynamic> standard = {};
  final Map<String, dynamic> transient = {};

  Map<String, dynamic> get variables => {...standard, ...transient};

  Future<void> initialize() async {}

  Future<void> dispose() async {
    standard.clear();
    transient.clear();
  }

  void reload(Map<String, dynamic> records) {
    standard.clear();
    standard.addAll(records);
  }

  void updateTransient(Map<String, dynamic> vars) {
    transient.clear();
    transient.addAll(vars);
  }
}
