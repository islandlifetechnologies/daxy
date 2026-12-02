import 'package:file/file.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

/// Configuration model for `DaxyServer`, loaded from and persisted to a
/// `config.yaml` file.
class const ServerConfig({
  final String? caCert,
  final String? caKey,
  final String ip = defaultIp,
  final String logging = defaultLogging,
  final int port = defaultPort,
  final int proxyPort = defaultProxyPort,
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
      ip: map['ip']?.toString() ?? defaultIp,
      logging: map['logging']?.toString() ?? defaultLogLevel,
      port: port,
      proxyPort: proxyPort,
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
          YamlWriter(
            allowUnquotedStrings: true,
          ).write(defaultConfig.toJson()),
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
      return ServerConfig.fromJson(
        parsed,
        defaultLogLevel: defaultLogLevel,
      );
    }

    return ServerConfig(logging: defaultLogLevel);
  }

  /// Serializes this [ServerConfig] to a JSON/YAML-compatible map.
  Map<String, dynamic> toJson() => {
    'ip': ip,
    'logging': logging,
    'port': port,
    'proxyPort': proxyPort,
    if (caCert != null && caKey != null)
      'ca': {
        'cert': caCert,
        'key': caKey,
      },
  };
}
