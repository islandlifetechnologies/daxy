import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/daxy_server.dart';

/// Server-side peer for the connecting Application.
///
/// The Application is the process being proxied. It connects via WebSocket and
/// the server registers the `proxy` RPC method on this peer, delegating every
/// inbound request to the injected [_onRequest] callback (the server's
/// full proxy flow).
class const DaxyApplication({
  /// Handles a `proxy` request and returns the resulting [DaxyProxyEntry].
  required final Future<DaxyProxyEntry> Function(ProxyParams request)
  _onRequest,
  required super.peer,

  /// The owning [DaxyServer], available to handlers that need it.
  required final DaxyServer server,
}) extends DaxyPeer {
  @override
  void initialize() {
    // Register the `proxy` method: every request the Application forwards is
    // routed to [_onRequest], which performs the full proxy flow.
    RpcMethod.proxy.listen(peer, (request) => _onRequest(request));

    super.initialize();
  }
}
