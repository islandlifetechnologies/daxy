enum ProxyOnType {
  request('Request'),
  response('Response');

  const ProxyOnType(this.display);

  static ProxyOnType lookup(
    String? value, {
    ProxyOnType defaultsTo = ProxyOnType.request,
  }) =>
      values.where((o) => value?.toLowerCase() == o.name).firstOrNull ??
      defaultsTo;

  final String display;
}
