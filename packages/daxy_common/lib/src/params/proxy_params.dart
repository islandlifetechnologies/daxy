import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'proxy_params.g.dart';

/// Parameters sent between the application and the server to handshake proxied
/// requests.
@JsonSerializable(explicitToJson: true)
class ProxyParams implements Jsonable {
  ProxyParams({required this.request});

  factory ProxyParams.fromJson(Map<String, dynamic> json) =>
      _$ProxyParamsFromJson(json);

  /// The request to attempt to proxy.
  final DaxyProxyEntry request;

  ProxyParams copyWith({DaxyProxyEntry? request}) =>
      ProxyParams(request: request ?? this.request);

  @override
  Map<String, dynamic> toJson() => _$ProxyParamsToJson(this);
}
