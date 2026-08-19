import 'dart:io';

import 'package:l10n_extractor/l10n_extractor.dart';
import 'package:test/test.dart';

void main() {
  test('CliRunner.version matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final declared = RegExp(r'^version:\s*(\S+)', multiLine: true)
        .firstMatch(pubspec)
        ?.group(1);

    expect(
      CliRunner.version,
      declared,
      reason: 'Bump CliRunner.version whenever pubspec.yaml changes, so '
          '`l10n_extractor --version` does not report a stale release.',
    );
  });
}
