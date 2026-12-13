import 'dart:convert';
import 'dart:io';

import 'package:fraktal_opcua_client/certificate_pin.dart';

/// An independent loopback identity generated for one test group.
final class EphemeralTlsIdentity {
  final Directory directory;
  final String certificatePath;
  final String keyPath;
  final String fingerprint;

  EphemeralTlsIdentity._(
    this.directory,
    this.certificatePath,
    this.keyPath,
    this.fingerprint,
  );

  static Future<EphemeralTlsIdentity> create() async {
    final directory = await Directory.systemTemp.createTemp(
      'fraktal_test_tls_',
    );
    final certificate = '${directory.path}/certificate.pem';
    final key = '${directory.path}/key.pem';
    try {
      final override = Platform.environment['FRAKTAL_TEST_OPENSSL'];
      final programFiles = Platform.environment['ProgramFiles'];
      final candidates = override != null
          ? [override]
          : [
              'openssl',
              if (Platform.isWindows && programFiles != null)
                '$programFiles/Git/usr/bin/openssl.exe',
              if (Platform.isWindows && programFiles != null)
                '$programFiles/Git/mingw64/bin/openssl.exe',
            ];
      ProcessResult? generated;
      for (final executable in candidates) {
        try {
          generated = await Process.run(executable, [
            'req',
            '-x509',
            '-newkey',
            'rsa:2048',
            '-nodes',
            '-sha256',
            '-keyout',
            key,
            '-out',
            certificate,
            '-days',
            '2',
            '-subj',
            '/CN=fraktal-loopback-test',
          ]);
          break;
        } on ProcessException {
          // Try the next documented executable location.
        }
      }
      if (generated == null) {
        throw StateError(
          'OpenSSL is required for loopback TLS tests. '
          'Install it on PATH or set FRAKTAL_TEST_OPENSSL to its executable.',
        );
      }
      if (generated.exitCode != 0) {
        throw StateError(
          'OpenSSL test identity generation failed '
          '(${generated.exitCode}): ${generated.stderr}',
        );
      }
      final pem = await File(certificate).readAsLines();
      final der = base64Decode(
        pem.where((line) => !line.startsWith('-----')).join(),
      );
      return EphemeralTlsIdentity._(
        directory,
        certificate,
        key,
        sha256Hex(der),
      );
    } catch (_) {
      await directory.delete(recursive: true);
      rethrow;
    }
  }

  Future<void> dispose() => directory.delete(recursive: true);
}
