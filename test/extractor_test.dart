import 'dart:convert';
import 'dart:io';

import 'package:l10n_extractor/l10n_extractor.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory project;

  setUp(() {
    project = Directory.systemTemp.createTempSync('l10n_extractor_test');
    _writeFile(project, 'lib/login_page.dart', '''
      import 'package:flutter/material.dart';

      class LoginPage extends StatelessWidget {
        @override
        Widget build(BuildContext context) {
          return Column(children: const [
            Text('Sign in'),
            Text('Forgot password?'),
            Text('Sign in'),
          ]);
        }
      }
    ''');
    _writeFile(project, 'lib/generated/messages.g.dart',
        "const ignored = 'Generated text';");
  });

  tearDown(() => project.deleteSync(recursive: true));

  ExtractorConfig config({
    List<String> locales = const ['en', 'ar'],
    String? source = 'en',
    bool prune = false,
    bool dryRun = false,
    OutputFormat format = OutputFormat.json,
    String? keysClassPath,
    String? reportPath,
  }) {
    return ExtractorConfig(
      projectRoot: project.path,
      include: const ['lib'],
      exclude: ExtractorConfig.defaultExclude,
      locales: locales,
      sourceLocale: source,
      outputDir: 'assets/translations',
      format: format,
      prune: prune,
      dryRun: dryRun,
      keysClassPath: keysClassPath,
      reportPath: reportPath,
    );
  }

  Map<String, dynamic> readJson(String relative) =>
      jsonDecode(File(p.join(project.path, relative)).readAsStringSync())
          as Map<String, dynamic>;

  test('writes the source locale with the original text and the rest empty',
      () {
    Extractor(config()).run();

    expect(readJson('assets/translations/en.json'), {
      'forgot_password': 'Forgot password?',
      'sign_in': 'Sign in',
    });
    expect(readJson('assets/translations/ar.json'), {
      'forgot_password': '',
      'sign_in': '',
    });
  });

  test('writes every locale empty when there is no source locale', () {
    Extractor(config(source: null)).run();
    expect(readJson('assets/translations/en.json').values, everyElement(''));
  });

  test('skips generated files', () {
    final result = Extractor(config()).run();
    expect(result.keyed.map((k) => k.value), isNot(contains('Generated text')));
  });

  test('counts every occurrence of a repeated string under one key', () {
    final result = Extractor(config()).run();
    final signIn = result.keyed.firstWhere((k) => k.key == 'sign_in');
    expect(signIn.occurrences, hasLength(2));
    expect(result.totalOccurrences, 3);
  });

  test('keeps translations that already exist on re-runs', () {
    Extractor(config()).run();
    _writeFile(project, 'assets/translations/ar.json',
        jsonEncode({'sign_in': 'تسجيل الدخول', 'forgot_password': ''}));

    final result = Extractor(config()).run();

    expect(readJson('assets/translations/ar.json')['sign_in'], 'تسجيل الدخول');
    expect(result.locales.last.added, 0);
  });

  test('adds only the new keys when the code changes', () {
    Extractor(config()).run();
    _writeFile(
        project, 'lib/home_page.dart', "const title = Text('My orders');");

    final result = Extractor(config()).run();

    expect(result.locales.first.added, 1);
    expect(readJson('assets/translations/en.json'),
        containsPair('my_orders', 'My orders'));
  });

  test('prune removes keys that are gone from the code', () {
    Extractor(config()).run();
    _writeFile(
        project,
        'assets/translations/en.json',
        jsonEncode({
          'sign_in': 'Sign in',
          'forgot_password': 'Forgot password?',
          'stale': 'Old'
        }));

    final result = Extractor(config(prune: true)).run();

    expect(
        readJson('assets/translations/en.json').containsKey('stale'), isFalse);
    expect(result.locales.first.pruned, 1);
  });

  test('dry run reports without touching the disk', () {
    final result = Extractor(config(dryRun: true)).run();

    expect(result.keyed, isNotEmpty);
    expect(Directory(p.join(project.path, 'assets')).existsSync(), isFalse);
  });

  test('a dry run still writes the report, and nothing else', () {
    Extractor(config(
      dryRun: true,
      reportPath: 'l10n_report.json',
      keysClassPath: 'lib/generated/locale_keys.g.dart',
    )).run();

    final report = jsonDecode(
            File(p.join(project.path, 'l10n_report.json')).readAsStringSync())
        as Map<String, dynamic>;
    final keys = (report['keys'] as List).cast<Map<String, dynamic>>();

    expect(
        keys.map((k) => k['key']), containsAll(['sign_in', 'forgot_password']));
    expect(
      keys.firstWhere((k) => k['key'] == 'sign_in')['occurrences'],
      hasLength(2),
    );
    expect(Directory(p.join(project.path, 'assets')).existsSync(), isFalse);
    expect(
      File(p.join(project.path, 'lib/generated/locale_keys.g.dart'))
          .existsSync(),
      isFalse,
    );
  });

  test('arb output carries the locale header and placeholder metadata', () {
    _writeFile(
        project, 'lib/greeting.dart', r"Widget g() => Text('Hi $name');");

    Extractor(config(format: OutputFormat.arb)).run();
    final arb = readJson('assets/translations/app_en.arb');

    expect(arb['@@locale'], 'en');
    expect(arb['hi'], 'Hi {name}');
    expect(arb['@hi'], {
      'placeholders': {
        'name': {'type': 'String'}
      }
    });
  });

  test('generates a keys class when asked', () {
    Extractor(config(keysClassPath: 'lib/generated/locale_keys.g.dart')).run();
    final generated =
        File(p.join(project.path, 'lib/generated/locale_keys.g.dart'))
            .readAsStringSync();

    expect(generated, contains("static const String signIn = 'sign_in';"));
  });

  test('never scans its own output directory', () {
    Extractor(config()).run();
    final result = Extractor(config()).run();

    expect(result.keyed, hasLength(2));
  });
}

void _writeFile(Directory root, String relative, String contents) {
  final file = File(p.join(root.path, relative));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(contents);
}
