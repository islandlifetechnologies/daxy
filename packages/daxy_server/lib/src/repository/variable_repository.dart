/// Factory that builds a fresh [VariableRepository].
typedef VariableFactory = VariableRepository Function();

/// Holds variables consumed when evaluating templates.
///
/// [standard] variables are persisted across restarts, while [transient]
/// variables are created at runtime by interceptors and lost on shutdown.
class VariableRepository() {
  /// Persisted variables, reloaded from disk.
  final Map<String, dynamic> standard = {};

  /// Runtime variables created by interceptors, lost on shutdown.
  final Map<String, dynamic> transient = {};

  /// The effective variables, with [transient] taking precedence over
  /// [standard].
  Map<String, dynamic> get variables => {...standard, ...transient};

  /// Clears both standard and transient variables.
  Future<void> dispose() async {
    standard.clear();
    transient.clear();
  }

  Future<void> initialize() async {}

  /// Replaces the [standard] variables with a freshly persisted set of [records].
  void reload(Map<String, dynamic> records) {
    standard.clear();
    standard.addAll(records);
  }

  /// Replaces the [transient] variables with [vars].
  void updateTransient(Map<String, dynamic> vars) {
    transient.clear();
    transient.addAll(vars);
  }
}
