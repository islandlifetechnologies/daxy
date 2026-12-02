/// The kind of persisted data a [PersistenceParams] message refers to.
enum PersistCollection {
  /// Persisted [ProxyInterceptor] definitions.
  interceptor,

  /// Persisted variables.
  variable,
}
