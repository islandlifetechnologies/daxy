import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:meta/meta.dart';

/// Abstract base for a server-side peer that wraps a json_rpc_2 [Peer].
///
/// Concrete peers ([DaxyApplication], [DaxyGui]) register their RPC handlers in
/// [initialize] and close the underlying connection in [dispose].
abstract class const DaxyPeer({
  /// The underlying json_rpc_2 peer backed by a WebSocket channel.
  required final Peer peer,
}) {
  /// Closes the underlying [peer], tearing down the WebSocket connection.
  @mustCallSuper
  void dispose() {
    peer.close();
  }

  /// Registers this peer's RPC method handlers.
  ///
  /// Subclasses must register their handlers and then call `super.initialize()`.
  @mustCallSuper
  void initialize() {}
}
