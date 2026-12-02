/// The kind of persisted data a [PersistenceParams] message refers to.
enum PersistCollection {
  /// Persisted ignore patterns for hiding matching requests in the GUI.
  ignore,

  /// Persisted [ProxyInterceptor] definitions.
  interceptor,

  /// Persisted variables.
  variable,
}
