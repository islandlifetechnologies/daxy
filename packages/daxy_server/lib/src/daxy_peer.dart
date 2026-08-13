import 'package:json_rpc_2/json_rpc_2.dart';
import 'package:meta/meta.dart';

abstract class DaxyPeer {
  const DaxyPeer({required this.peer});

  final Peer peer;

  @mustCallSuper
  void initialize() {}

  @mustCallSuper
  void dispose() {
    peer.close();
  }
}
