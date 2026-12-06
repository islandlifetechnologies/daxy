import 'package:daxy_common/daxy_common.dart';
import 'package:json_annotation/json_annotation.dart';

part 'proxy_params.g.dart';

/// Parameters sent between the application and the server to handshake proxied
/// requests.
@JsonSerializable(explicitToJson: true)
class const ProxyParams({
  /// The request to attempt to proxy.
  required final DaxyProxyEntry request,
}) implements Jsonable {
  factory ProxyParams.fromJson(Map<String, dynamic> json) =>
      _$ProxyParamsFromJson(json);

  /// Returns a copy of these params carrying a different [request].
  ProxyParams copyWith({DaxyProxyEntry? request}) =>
      ProxyParams(request: request ?? this.request);

  @override
  Map<String, dynamic> toJson() => _$ProxyParamsToJson(this);
}
