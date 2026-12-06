/// The side of a proxied request/response an interceptor or responder acts on.
enum ProxyOnType {
  /// The interceptor applies to the request before it reaches the application.
  request('Request'),

  /// The interceptor applies to the response the application produced.
  response('Response');

  const ProxyOnType(this.display);

  /// The human-facing label for this side.
  final String display;

  /// Resolves a [value] (matched case-insensitively against [name]) to a
  /// [ProxyOnType], falling back to [defaultsTo] when it is `null` or unknown.
  static ProxyOnType lookup(
    String? value, {
    ProxyOnType defaultsTo = ProxyOnType.request,
  }) =>
      values.where((o) => value?.toLowerCase() == o.name).firstOrNull ??
      defaultsTo;
}
