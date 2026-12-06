import 'dart:convert';
import 'dart:io' hide Directory, File, FileSystemEntity, Link;

import 'package:file/file.dart';
import 'package:file/local.dart';
import 'package:logging/logging.dart';
import 'package:meta/meta.dart';

final _logger = Logger('install_cert');

/// Installs the proxy's CA certificate into the operating system's trust store
/// so that intercepted TLS traffic is trusted without warnings.
///
/// - **macOS** — installed into the user's *login* keychain, which does not
///   require `sudo`.
/// - **Linux** — copied into `/usr/local/share/ca-certificates` and
///   `update-ca-certificates` is run; if the unprivileged attempt fails, it is
///   retried with `sudo`.
/// - **Windows** — added to the `Root` store with `certutil` (this may require
///   administrator privileges).
///
/// If the underlying OS command prompts the user (for example, to unlock the
/// login keychain on macOS, or to enter a `sudo` password), the prompt is shown
/// to the user and their reply is forwarded to the command's standard input.
///
/// [certPath] is the path to the CA certificate PEM to install, or [certPem]
/// is the raw PEM string (which will be written to a temporary file for the OS
/// installer and cleaned up afterwards). Returns the exit code of the final
/// command run (0 on success, non-zero on failure).
Future<int> installCaCertificate({
  String? certPath,
  String? certPem,
  @visibleForTesting FileSystem fs = const LocalFileSystem(),
}) async {
  if (certPath == null && certPem == null) {
    throw ArgumentError('Either certPath or certPem must be provided.');
  }

  Directory? tempDir;
  try {
    final String effectivePath;
    if (certPath != null) {
      effectivePath = certPath;
    } else {
      tempDir = fs.systemTempDirectory.createTempSync('daxy_ca_');
      final tempFile = fs.file('${tempDir.path}/daxy-ca.pem')
        ..writeAsStringSync(certPem!);
      effectivePath = tempFile.path;
    }

    switch (Platform.operatingSystem) {
      case 'macos':
        return await _installMacOS(effectivePath);
      case 'linux':
        return await _installLinux(effectivePath);
      case 'windows':
        return await _installWindows(effectivePath);
      default:
        return await _installGeneric(effectivePath);
    }
  } finally {
    if (tempDir != null && tempDir.existsSync()) {
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    }
  }
}

/// Runs [executable] [args] in a child process, relaying the child's output to
/// the console and the user's terminal input to the child's standard input.
///
/// This is what allows the installer to surface an interactive prompt emitted by
/// the OS command (for example, unlocking the login keychain on macOS, or
/// entering a `sudo` password): the prompt is printed for the user, the user's
/// reply is read, and that reply is written to the child's standard input.
/// Returns the child process's exit code.
///
/// Note: because the terminal echoes the user's input, any password entered in
/// response to a prompt is visible on screen.
Future<int> runInteractive(
  String executable,
  List<String> args, {
  Map<String, String>? environment,
}) async {
  Process process;
  try {
    process = await Process.start(executable, args, environment: environment);
  } on ProcessException catch (e) {
    _logger.warning('Failed to start "$executable": ${e.message}');
    return 127;
  }

  // Surface the child's output so the user can read any prompt it prints.
  final outSub = process.stdout
      .transform(utf8.decoder)
      .listen((data) => stdout.write(data));
  final errSub = process.stderr
      .transform(utf8.decoder)
      .listen((data) => stderr.write(data));

  // Forward the user's input to the child's standard input, line by line, so
  // that any prompt the command emits can be answered. Writes are best effort:
  // once the child's standard input is closed we stop forwarding.
  var stdinClosed = false;
  void forwardUserLine(String line) {
    if (stdinClosed) return;
    try {
      process.stdin.writeln(line);
    } on IOException {
      stdinClosed = true;
    }
  }

  final inputSub = stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .listen(forwardUserLine);

  // When the child exits, stop relaying user input.
  final code = await process.exitCode;
  await inputSub.cancel();
  await outSub.cancel();
  await errSub.cancel();
  return code;
}

/// Installs the certificate into the user's login keychain on macOS.
///
/// Unlike the system keychain (which needs `sudo`), the login keychain is
/// owned by the user, so no elevated privileges are required. The `-k` flag
/// targets the keychain explicitly; the default is the login keychain.
Future<int> _installMacOS(String certPath) async {
  final target = _defaultLoginKeychain();
  _logger.info('Installing into keychain: $target');
  _logger.info('This adds the cert to your login keychain (no sudo required).');
  return runInteractive('security', [
    'add-trusted-cert',
    '-r',
    'trustRoot',
    '-k',
    target,
    certPath,
  ]);
}

/// Resolves the path to the user's login keychain.
///
/// Modern macOS may store the login keychain as `login.keychain-db`, while
/// classic macOS uses `login.keychain`. Prefer whichever exists, falling back
/// to the classic name.
String _defaultLoginKeychain({
  @visibleForTesting FileSystem fs = const LocalFileSystem(),
}) {
  final home = Platform.environment['HOME'] ?? '.';
  const db = 'login.keychain-db';
  const classic = 'login.keychain';
  final dbPath = '$home/Library/Keychains/$db';
  final classicPath = '$home/Library/Keychains/$classic';
  if (fs.file(dbPath).existsSync()) return dbPath;
  if (fs.file(classicPath).existsSync()) return classicPath;
  return classicPath;
}

/// Installs the certificate on a Debian/Ubuntu-style Linux system by copying it
/// into the shared CA directory and regenerating the system trust bundle.
///
/// Writing `/usr/local/share/ca-certificates` and running
/// `update-ca-certificates` generally requires elevated privileges, so the
/// unprivileged attempt is made first and, if it fails, the steps are retried
/// with `sudo`. Because the commands are run through [runInteractive], the
/// `sudo` password prompt (if any) is surfaced to the user and their reply is
/// forwarded.
Future<int> _installLinux(String certPath) async {
  const destDir = '/usr/local/share/ca-certificates';
  const destName = 'dart-proxy.crt';
  const dest = '$destDir/$destName';

  // Try the unprivileged path first (e.g. a user-writable prefix, or the user
  // is already root).
  _logger.info('Copying $certPath → $dest');
  final copy = await runInteractive('install', ['-m', '0444', certPath, dest]);
  if (copy == 0) {
    _logger.info('Running update-ca-certificates');
    final update = await runInteractive('update-ca-certificates', const []);
    if (update == 0) return 0;
    // The copy succeeded but the refresh failed; retry the refresh elevated.
    _logger.warning('update-ca-certificates failed; retrying with sudo…');
    return runInteractive('sudo', const ['update-ca-certificates']);
  }

  // The copy failed, most likely because writing $destDir needs elevated
  // privileges. Retry both steps with sudo.
  _logger.warning(
    'Unprivileged install failed (exit code $copy) — writing $destDir '
    'likely needs elevated privileges. Retrying with sudo…',
  );
  final sudoCopy = await runInteractive('sudo', [
    'install',
    '-m',
    '0444',
    certPath,
    dest,
  ]);
  if (sudoCopy != 0) {
    _logger.warning(
      'sudo install failed (exit code $sudoCopy). Try running manually:\n'
      '  sudo install -m 0444 $certPath $dest',
    );
    return sudoCopy;
  }
  final sudoUpdate = await runInteractive('sudo', const [
    'update-ca-certificates',
  ]);
  if (sudoUpdate != 0) {
    _logger.warning(
      'sudo update-ca-certificates failed (exit code $sudoUpdate). '
      'Try running manually:\n'
      '  sudo update-ca-certificates',
    );
  }
  return sudoUpdate;
}

/// Installs the certificate into the Windows `Root` store with `certutil`.
///
/// Writing the `Root` store generally requires an elevated terminal.
Future<int> _installWindows(String certPath) async {
  _logger.info('Adding $certPath to the Root certificate store via certutil');
  final code = await runInteractive('certutil', [
    '-addstore',
    'Root',
    certPath,
  ]);
  if (code != 0) {
    _logger.warning(
      'certutil may require an elevated (administrator) terminal '
      'to write the Root store.',
    );
  }
  return code;
}

/// No built-in installer for this platform; direct the user to a manual install.
Future<int> _installGeneric(String certPath) async {
  _logger.warning(
    'Automatic certificate installation is not supported on '
    '${Platform.operatingSystem}.',
  );
  _logger.warning('Install $certPath into your system trust store manually.');
  return 1;
}
