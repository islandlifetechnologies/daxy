import 'dart:convert';
import 'dart:io' hide Directory, File, FileSystemEntity, Link;
import 'dart:typed_data';

import 'package:io_ext/io_ext.dart';
import 'package:logging/logging.dart';

final _log = Logger('dart_proxy.ca');

/// Manages the proxy's Certificate Authority (CA) and issues per-host
/// leaf certificates on demand.
///
/// Export [caCertPem] and install it as a trusted root in the OS / browser
/// so that intercepted TLS connections are accepted without warnings.
class CertificateAuthority._({
  required final String _caCertPem,
  required final String _caKeyPem,
}) {
  /// Creates a new [CertificateAuthority] with a freshly generated RSA key
  /// pair of [keySize] bits, the given [subject] distinguished name, and a
  /// self-signed CA certificate valid for [validityDays] days.
  factory CertificateAuthority.generate({
    int keySize = defaultKeySize,
    String subject = defaultSubject,
    int validityDays = defaultValidityDays,
  }) {
    _log.fine('Generating CA key pair...');

    final tempDir = fs.systemTempDirectory.createTempSync('dart_proxy_ca_');
    final keyPath = '${tempDir.path}${Platform.pathSeparator}ca.key';
    final certPath = '${tempDir.path}${Platform.pathSeparator}ca.pem';

    final openssl = Process.runSync('openssl', ['--version']);
    if (openssl.exitCode != 0) {
      throw StateError('''
Unable to locate openssl.  Please install it and then try again.
  https://devolutions.net/blog/tutorial-manually-installing-openssl-on-windows-linux-macos/
''');
    }

    final keyGen = Process.runSync('openssl', [
      'genrsa',
      '-out',
      keyPath,
      keySize.toString(),
    ]);
    if (keyGen.exitCode != 0) {
      throw StateError('''
Failed to generate CA RSA key: ${keyGen.stderr}.

${keyGen.stdout}
${keyGen.stderr}
''');
    }

    final certGen = Process.runSync('openssl', [
      'req',
      '-x509',
      '-new',
      '-key',
      keyPath,
      '-sha256',
      '-days',
      validityDays.toString(),
      '-subj',
      subject,
      '-out',
      certPath,
      '-addext',
      'basicConstraints=critical,CA:TRUE',
      '-addext',
      'keyUsage=critical,keyCertSign,cRLSign',
      '-addext',
      'subjectKeyIdentifier=hash',
    ]);
    if (certGen.exitCode != 0) {
      throw StateError('Failed to generate CA certificate: ${certGen.stderr}');
    }

    final keyPem = fs.file(keyPath).readAsStringSync().trim();
    final certPem = fs.file(certPath).readAsStringSync().trim();

    _log.info('CA certificate generated.');
    return CertificateAuthority._(caCertPem: certPem, caKeyPem: keyPem);
  }

  /// Loads a [CertificateAuthority] from previously persisted PEM files.
  ///
  /// [certPem] is the CA certificate and [keyPem] is the matching private key.
  factory CertificateAuthority.fromPem({
    required String certPem,
    required String keyPem,
  }) {
    return CertificateAuthority._(caCertPem: certPem, caKeyPem: keyPem);
  }

  /// Default RSA key size in bits for a generated CA private key.
  static const defaultKeySize = 2048;

  /// Default subject distinguished name for a generated CA certificate.
  static const defaultSubject = '/CN=Dart Proxy CA/O=Dart Proxy/OU=MITM/C=US';

  /// Default validity period in days for a generated CA certificate.
  static const defaultValidityDays = 3650;

  /// Cache of generated leaf certificates keyed by hostname.
  final Map<String, _LeafContext> _leafCache = {};

  static bool _isIp(String host) => InternetAddress.tryParse(host) != null;

  static Uint8List _latin1(String s) => latin1.encode(s);

  /// The PEM-encoded CA root certificate.
  String get caCertPem => _caCertPem;

  /// The PEM-encoded CA private key.
  String get caKeyPem => _caKeyPem;

  /// Returns a [SecurityContext] loaded with a leaf certificate for [host].
  ///
  /// Leaf certificates are cached; each host is only signed once per
  /// process lifetime.
  SecurityContext securityContextForHost(String host) {
    final leaf = _leafCache.putIfAbsent(host, () => _generateLeafCert(host));
    final ctx = SecurityContext()
      ..useCertificateChainBytes(_latin1('${leaf.certPem}\n$_caCertPem'))
      ..usePrivateKeyBytes(_latin1(leaf.keyPem));
    return ctx;
  }

  _LeafContext _generateLeafCert(String host) {
    _log.fine('Generating leaf certificate for: $host');

    final tempDir = fs.systemTempDirectory.createTempSync('dart_proxy_leaf_');
    final caKeyPath = '${tempDir.path}${Platform.pathSeparator}ca.key';
    final caCertPath = '${tempDir.path}${Platform.pathSeparator}ca.pem';
    final keyPath = '${tempDir.path}${Platform.pathSeparator}leaf.key';
    final csrPath = '${tempDir.path}${Platform.pathSeparator}leaf.csr';
    final certPath = '${tempDir.path}${Platform.pathSeparator}leaf.pem';
    final extPath = '${tempDir.path}${Platform.pathSeparator}leaf.ext';

    fs.file(caKeyPath).writeAsStringSync(_caKeyPem);
    fs.file(caCertPath).writeAsStringSync(_caCertPem);

    final keyGen = Process.runSync('openssl', [
      'genrsa',
      '-out',
      keyPath,
      '2048',
    ]);
    if (keyGen.exitCode != 0) {
      throw StateError('Failed to generate leaf RSA key: ${keyGen.stderr}');
    }

    final hostName = host.replaceAll('*', 'star');
    final subj = '/CN=$hostName/O=Dart Proxy (leaf)/C=US';
    final csrGen = Process.runSync('openssl', [
      'req',
      '-new',
      '-key',
      keyPath,
      '-subj',
      subj,
      '-out',
      csrPath,
    ]);
    if (csrGen.exitCode != 0) {
      throw StateError('Failed to generate leaf CSR: ${csrGen.stderr}');
    }

    final sans = <String>[host];
    if (!_isIp(host) && host.contains('.')) {
      final parts = host.split('.');
      if (parts.length >= 2) {
        sans.add('*.${parts.sublist(parts.length - 2).join('.')}');
      }
    }
    final sanList = sans.map((value) => 'DNS:$value').join(',');
    final ext =
        '''
[ v3_req ]
basicConstraints=CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth,clientAuth
subjectAltName=$sanList
authorityKeyIdentifier=keyid,issuer
subjectKeyIdentifier=hash
''';
    fs.file(extPath).writeAsStringSync(ext);

    final certGen = Process.runSync('openssl', [
      'x509',
      '-req',
      '-in',
      csrPath,
      '-CA',
      caCertPath,
      '-CAkey',
      caKeyPath,
      '-CAcreateserial',
      '-out',
      certPath,
      '-days',
      '365',
      '-sha256',
      '-extfile',
      extPath,
      '-extensions',
      'v3_req',
    ]);
    if (certGen.exitCode != 0) {
      throw StateError('Failed to sign leaf certificate: ${certGen.stderr}');
    }

    return _LeafContext(
      certPem: fs.file(certPath).readAsStringSync().trim(),
      keyPem: fs.file(keyPath).readAsStringSync().trim(),
    );
  }
}

class const _LeafContext({
  required final String certPem,
  required final String keyPem,
});
