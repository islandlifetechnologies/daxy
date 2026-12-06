/// The top-level navigation tabs shown in the Daxy GUI.
enum Tabs {
  /// The tab listing live proxied request/response conversations.
  proxy,

  /// The tab listing the persisted interceptors.
  interceptors,

  /// The tab listing standard and transient variables.
  variables;

  /// The [go_router] path for this tab, e.g. `/home/proxy`.
  String get route => '/home/$name';
}
