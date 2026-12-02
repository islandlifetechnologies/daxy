import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:yaml_writer/yaml_writer.dart';
import 'package:yaon/yaon.dart';

import 'certificate_authority.dart';
import 'install_cert.dart';

/// Default file name for the configuration file where the CA certificate and
/// private key are stored.
const defaultConfigFile = CertificateHelper.defaultConfigFile;

final _logger = Logger('dart_proxy.certificate_helper');

/// Helper methods for loading, splitting, and generating CA certificates and
/// private keys stored in a `config.yaml` file.
class const CertificateHelper._() {
  /// Default file name for the configuration file containing the CA
  /// certificate and private key.
  static const defaultConfigFile = 'config.yaml';

  /// Generates a fresh CA certificate/key pair and writes it into the YAML
  /// configuration file at [configPath] (defaulting to [defaultConfigFile]),
  /// preserving any existing configuration keys.
  ///
  /// Returns the generated [CertificateAuthority] and the written
  /// configuration [File].
  static (CertificateAuthority, File) generateCa({
    String configPath = defaultConfigFile,
    @visibleForTesting FileSystem fs = const LocalFileSystem(),
    int keySize = CertificateAuthority.defaultKeySize,
    String subject = CertificateAuthority.defaultSubject,
    int validityDays = CertificateAuthority.defaultValidityDays,
  }) {
    final ca = CertificateAuthority.generate(
      keySize: keySize,
      subject: subject,
      validityDays: validityDays,
    );
    final configFile = fs.file(configPath);
    final config = <String, dynamic>{};

    if (configFile.existsSync()) {
      final existing = configFile.readAsStringSync().trim();
      if (existing.isNotEmpty) {
        final parsed = yaon.parse(existing);
        if (parsed is Map) {
          for (final entry in parsed.entries) {
            config[entry.key.toString()] = entry.value;
          }
        }
      }
    }

    config['ca'] = {
      'cert': ca.caCertPem,
      'key': ca.caKeyPem,
    };

    configFile
      ..createSync(recursive: true)
      ..writeAsStringSync(
        YamlWriter(allowUnquotedStrings: true).write(config),
      );

    _logger.info('Wrote CA certificate and private key to $configPath');
    _logger.info(
      '\n=== Install this CA certificate in your OS trust store ===\n'
      '${ca.caCertPem}\n'
      '============================================================',
    );
    return (ca, configFile);
  }

  /// Returns `true` if [configPath] exists and contains both a CA certificate
  /// and private key.
  static bool hasCa({String configPath = defaultConfigFile, @visibleForTesting FileSystem fs = const LocalFileSystem()}) =>
      _readCaFromConfig(fs.file(configPath)) != null;

  /// Installs the CA certificate from [configPath] into the OS trust store.
  ///
  /// If no certificate has been generated in [configPath] yet and [generate]
  /// is `true`, generates and writes the certificate to [configPath] first.
  static Future<(CertificateAuthority, File)> installCa({
    String configPath = defaultConfigFile,
    bool generate = true,
    int keySize = CertificateAuthority.defaultKeySize,
    String subject = CertificateAuthority.defaultSubject,
    int validityDays = CertificateAuthority.defaultValidityDays,
  }) => loadOrGenerate(
    configPath: configPath,
    generate: generate,
    install: true,
    keySize: keySize,
    subject: subject,
    validityDays: validityDays,
  );

  /// Loads an existing [CertificateAuthority] from [configPath] or generates a
  /// new one and writes it to [configPath] when [generate] is `true`.
  ///
  /// Throws a [StateError] if no certificate is present in [configPath] and
  /// [generate] is `false`.
  static (CertificateAuthority, File) loadCa({
    String configPath = defaultConfigFile,
    @visibleForTesting FileSystem fs = const LocalFileSystem(),
    bool generate = true,
    int keySize = CertificateAuthority.defaultKeySize,
    String subject = CertificateAuthority.defaultSubject,
    int validityDays = CertificateAuthority.defaultValidityDays,
  }) {
    final configFile = fs.file(configPath);
    final caPair = _readCaFromConfig(configFile);
    if (caPair != null) {
      _logger.info('Loading CA from $configPath');
      final ca = CertificateAuthority.fromPem(
        certPem: caPair.certPem,
        keyPem: caPair.keyPem,
      );
      return (ca, configFile);
    }

    if (generate) {
      _logger.info('Generating new CA key pair (this may take a moment)…');
      final (ca, file) = generateCa(
        configPath: configPath,
        keySize: keySize,
        subject: subject,
        validityDays: validityDays,
      );
      _logger.info('CA key pair written to $configPath');
      return (ca, file);
    }

    throw StateError(
      'No certificate provided in $configPath and no generation allowed; '
      'aborting.',
    );
  }

  /// Loads an existing [CertificateAuthority] from [configPath] or generates a
  /// new one via [loadCa], and optionally installs the certificate into the OS
  /// trust store when [install] is `true`.
  static Future<(CertificateAuthority, File)> loadOrGenerate({
    String configPath = defaultConfigFile,
    bool generate = true,
    bool install = false,
    int keySize = CertificateAuthority.defaultKeySize,
    String subject = CertificateAuthority.defaultSubject,
    int validityDays = CertificateAuthority.defaultValidityDays,
  }) async {
    final (ca, configFile) = loadCa(
      configPath: configPath,
      generate: generate,
      keySize: keySize,
      subject: subject,
      validityDays: validityDays,
    );

    if (install) {
      await installCaCertificate(certPem: ca.caCertPem);
    }

    return (ca, configFile);
  }

  /// Splits a PEM blob that may contain both a CA certificate and its private
  /// key (as produced by OpenSSL, e.g. `openssl pkcs12 -export -outform PEM`
  /// or a concatenated cert+key) into the separate certificate and key PEM
  /// strings.
  ///
  /// Returns `(certPem, keyPem)`.
  ///
  /// Throws [StateError] if either the certificate or the private key block is
  /// missing.
  static ({String certPem, String keyPem}) splitCaPem(String pem) {
    const certLabel = 'CERTIFICATE';
    const keyLabels = {
      'PRIVATE KEY',
      'RSA PRIVATE KEY',
      'EC PRIVATE KEY',
      'DSA PRIVATE KEY',
      'ENCRYPTED PRIVATE KEY',
    };

    String? cert;
    String? key;
    var index = 0;

    while (true) {
      final start = pem.indexOf('-----BEGIN', index);
      if (start < 0) break;
      final labelStart = start + '-----BEGIN'.length;
      final labelEnd = pem.indexOf('-----', labelStart);
      final label = pem.substring(labelStart, labelEnd).trim();

      final bodyStart = labelEnd + 5;
      final endFooter = '-----END $label-----';
      final bodyEnd = pem.indexOf(endFooter, bodyStart);
      if (bodyEnd < 0) break;
      final blockEnd = bodyEnd + endFooter.length;
      final block = pem.substring(start, blockEnd).trim();

      if (label == certLabel) {
        cert = block;
      } else if (keyLabels.contains(label)) {
        key = block;
      }

      index = blockEnd;
    }

    if (cert == null || key == null) {
      throw StateError(
        'The file must contain both a CA certificate and its private key.\n'
        'Found: '
        '${cert == null ? '(no certificate)' : 'certificate'} + '
        '${key == null ? '(no private key)' : 'private key'}.',
      );
    }

    return (certPem: cert, keyPem: key);
  }

  static ({String certPem, String keyPem})? _readCaFromConfig(File configFile) {
    if (!configFile.existsSync()) {
      return null;
    }
    final content = configFile.readAsStringSync().trim();
    if (content.isEmpty) {
      return null;
    }
    final dynamic parsed;
    try {
      parsed = yaon.parse(content);
    } catch (_) {
      return null;
    }
    if (parsed is! Map) {
      return null;
    }

    final ca = parsed['ca'];
    if (ca is Map) {
      final cert = ca['cert']?.toString().trim();
      final key = ca['key']?.toString().trim();
      if (cert != null && cert.isNotEmpty && key != null && key.isNotEmpty) {
        return (certPem: cert, keyPem: key);
      }
    } else if (ca is String && ca.trim().isNotEmpty) {
      return splitCaPem(ca);
    }

    final cert = (parsed['caCert'] ?? parsed['ca-cert'])?.toString().trim();
    final key = (parsed['caKey'] ?? parsed['ca-key'])?.toString().trim();
    if (cert != null && cert.isNotEmpty && key != null && key.isNotEmpty) {
      return (certPem: cert, keyPem: key);
    }

    return null;
  }
}

/// Generates a fresh CA certificate/key pair and writes it to [configPath]
/// (defaulting to [defaultConfigFile]).
///
/// Returns the generated [CertificateAuthority] and the written [File].
(CertificateAuthority, File) generateCa({
  String configPath = defaultConfigFile,
  int keySize = CertificateAuthority.defaultKeySize,
  String subject = CertificateAuthority.defaultSubject,
  int validityDays = CertificateAuthority.defaultValidityDays,
}) => CertificateHelper.generateCa(
  configPath: configPath,
  keySize: keySize,
  subject: subject,
  validityDays: validityDays,
);

/// Loads an existing [CertificateAuthority] from [configPath] or generates a
/// new one.
(CertificateAuthority, File) loadCa({
  String configPath = defaultConfigFile,
  bool generate = true,
  int keySize = CertificateAuthority.defaultKeySize,
  String subject = CertificateAuthority.defaultSubject,
  int validityDays = CertificateAuthority.defaultValidityDays,
}) => CertificateHelper.loadCa(
  configPath: configPath,
  generate: generate,
  keySize: keySize,
  subject: subject,
  validityDays: validityDays,
);

/// Splits a combined PEM string into separate `(certPem, keyPem)` blocks.
({String certPem, String keyPem}) splitCaPem(String pem) =>
    CertificateHelper.splitCaPem(pem);
