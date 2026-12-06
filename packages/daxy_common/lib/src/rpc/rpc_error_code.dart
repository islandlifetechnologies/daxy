/// Error codes the Daxy server can return over the RPC bridge, keyed to the
/// failure that happened while trying to proxy a request.
enum RpcErrorCode {
  /// The application threw while executing the live call.
  failedExecute,

  /// No application was attached to the server to handle the request.
  noApplicationConnected,

  /// No execution was defined for the given index.
  noExecuteForIndex,

  /// The application did not produce a response.
  noResponseFromApplication,

  /// The requested RPC operation is not implemented by this side.
  notImplemented,
}
