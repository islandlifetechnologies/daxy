import 'package:daxy_server/daxy_server.dart';

/// Server-side peer for a connecting headless client.
///
/// Multiple headless clients may be attached simultaneously alongside the single
/// [DaxyGui]. Headless clients receive all server notifications and may also be
/// queried via `onIntercept` for dynamic, non-persisted interceptor responses.
class const DaxyHeadless({required super.peer}) extends DaxyPeer {}
