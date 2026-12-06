import 'package:file/file.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

/// A single rule in `ignore` or `record` matching requests by URL and/or HTTP
/// method regular expressions.
class RequestFilterRule({final String? method, final String? url}) {
  this
    : _methodRegex = method == null
          ? null
          : RegExp(method, caseSensitive: false),
      _urlRegex = url == null ? null : RegExp(url);

  /// Parses a [RequestFilterRule] from a YAML/JSON entry (either a [String]
  /// URL regex or a [Map] with `url` and/or `method` regex keys).
  factory RequestFilterRule.fromYaml(dynamic entry) {
    if (entry is String) {
      return RequestFilterRule(url: entry);
    }
    if (entry is Map) {
      return RequestFilterRule(
        method: entry['method']?.toString(),
        url: entry['url']?.toString(),
      );
    }
    throw FormatException(
      'Invalid filter rule "$entry": expected String or Map.',
    );
  }

  final RegExp? _methodRegex;
  final RegExp? _urlRegex;

  /// Returns `true` if a request with [method] and [url] matches this rule.
  bool matches({required String method, required String url}) {
    if (_urlRegex != null && !_urlRegex.hasMatch(url)) {
      return false;
    }
    if (_methodRegex != null && !_methodRegex.hasMatch(method)) {
      return false;
    }
    return _urlRegex != null || _methodRegex != null;
  }

  /// Serializes this rule back to a YAML/JSON-compatible [String] or [Map].
  dynamic toJson() {
    if (method == null && url != null) {
      return url;
    }
    return <String, dynamic>{
      if (url != null) 'url': url,
      if (method != null) 'method': method,
    };
  }
}

/// Configuration model for `DaxyServer`, loaded from and persisted to a
/// `config.yaml` file.
class const ServerConfig({
  final String? caCert,
  final String? caKey,
  final List<RequestFilterRule>? ignore,
  final String ip = defaultIp,
  final String logging = defaultLogging,
  final int port = defaultPort,
  final int proxyPort = defaultProxyPort,
  final List<RequestFilterRule>? record,
}) {
  /// Parses a [ServerConfig] from a decoded YAML/JSON [map].
  factory ServerConfig.fromJson(
    Map<dynamic, dynamic> map, {
    String defaultLogLevel = defaultLogging,
  }) {
    final rawPort = map['port'];
    final port = switch (rawPort) {
      int() => rawPort,
      num() => rawPort.toInt(),
      String() => int.tryParse(rawPort) ?? defaultPort,
      _ => defaultPort,
    };

    final rawProxyPort = map['proxyPort'] ?? map['proxy-port'];
    final proxyPort = switch (rawProxyPort) {
      int() => rawProxyPort,
      num() => rawProxyPort.toInt(),
      String() => int.tryParse(rawProxyPort) ?? defaultProxyPort,
      _ => defaultProxyPort,
    };

    String? caCert;
    String? caKey;
    final ca = map['ca'];
    if (ca is Map) {
      caCert = ca['cert']?.toString();
      caKey = ca['key']?.toString();
    } else {
      caCert = (map['caCert'] ?? map['ca-cert'])?.toString();
      caKey = (map['caKey'] ?? map['ca-key'])?.toString();
    }

    return ServerConfig(
      caCert: caCert,
      caKey: caKey,
      ignore: _parseFilterRules(map['ignore']),
      ip: map['ip']?.toString() ?? defaultIp,
      logging: map['logging']?.toString() ?? defaultLogLevel,
      port: port,
      proxyPort: proxyPort,
      record: _parseFilterRules(map['record']),
    );
  }

  /// Default IP address to bind the WebSocket server to.
  static const defaultIp = '0.0.0.0';

  /// Default logging level name.
  static const defaultLogging = 'INFO';

  /// Default WebSocket server port.
  static const defaultPort = 5433;

  /// Default HTTP/HTTPS proxy port.
  static const defaultProxyPort = 8888;

  /// Loads a [ServerConfig] from [file], creating a default configuration file
  /// if [file] does not yet exist and printing a message stating that the
  /// config file was created.
  static ServerConfig loadOrCreate(
    File file, {
    String defaultLogLevel = defaultLogging,
    void Function(String message)? onCreated,
  }) {
    if (!file.existsSync()) {
      final defaultConfig = ServerConfig(logging: defaultLogLevel);
      file
        ..createSync(recursive: true)
        ..writeAsStringSync(
          YamlWriter(allowUnquotedStrings: true).write(defaultConfig.toJson()),
        );
      // ignore: avoid_print
      final printer = onCreated ?? print;
      printer('Created default config file at ${file.path}');
      return defaultConfig;
    }

    final content = file.readAsStringSync().trim();
    if (content.isEmpty) {
      return ServerConfig(logging: defaultLogLevel);
    }

    final parsed = yaon.parse(content);
    if (parsed is Map) {
      return ServerConfig.fromJson(parsed, defaultLogLevel: defaultLogLevel);
    }

    return ServerConfig(logging: defaultLogLevel);
  }

  static List<RequestFilterRule>? _parseFilterRules(dynamic raw) {
    if (raw is! List) return null;
    return raw.map(RequestFilterRule.fromYaml).toList();
  }

  /// Serializes this [ServerConfig] to a JSON/YAML-compatible map.
  Map<String, dynamic> toJson() => {
    'ip': ip,
    'logging': logging,
    'port': port,
    'proxyPort': proxyPort,
    if (caCert != null && caKey != null) 'ca': {'cert': caCert, 'key': caKey},
    if (ignore != null) 'ignore': ignore!.map((r) => r.toJson()).toList(),
    if (record != null) 'record': record!.map((r) => r.toJson()).toList(),
  };
}
