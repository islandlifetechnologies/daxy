/// The origin of a variable and, consequently, whether it is persisted.
enum VariableType {
  /// Variables input via the Daxy GUI or edited via storage and persisted by
  /// the server.
  standard('Standard'),

  /// Variables that are created by interceptors.  Transient variables do not
  /// persist and are lost when the server is shut down.
  transient('Transient');

  const VariableType(this.display);

  final String display;
}
