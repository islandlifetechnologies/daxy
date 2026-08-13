import 'package:daxy_common/daxy_common.dart';
import 'package:daxy_server/daxy_server.dart';

class DaxyApplication extends DaxyPeer {
  DaxyApplication({
    required this._onRequest,
    required super.peer,
    required this.server,
  });

  final DaxyServer server;
  final Future<DaxyProxyEntry> Function(ProxyParams request) _onRequest;

  @override
  void initialize() {
    RpcMethod.proxy.listen(peer, (request) => _onRequest(request));

    super.initialize();
  }
}
