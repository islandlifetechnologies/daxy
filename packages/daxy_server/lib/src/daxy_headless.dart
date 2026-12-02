import 'package:daxy_server/daxy_server.dart';

/// Server-side peer for a connecting headless client.
///
/// Multiple headless clients may be attached simultaneously alongside the single
/// [DaxyGui]. Headless clients receive all server notifications but are never
/// asked for interactive responses.
class const DaxyHeadless({required super.peer}) extends DaxyPeer {}
