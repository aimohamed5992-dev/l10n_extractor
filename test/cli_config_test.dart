import 'dart:convert';
import 'dart:io';

import 'package:l10n_extractor/l10n_extractor.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

/// The CLI has to let `l10n_extractor.yaml` decide anything the user did not
/// type on the command line. A flag that defaults to `false` instead of `null`
/// silently overrides the config file, which is easy to get wrong.
void main() {
  late Directory project;

  setUp(() {
    project = Directory.systemTemp.createTempSync('l10n_extractor_cli');
    _write(project, 'lib/login_page.dart', "const t = Text('Sign in');");
  });

  tearDown(() => project.deleteSync(recursive: true));

  Future<int> run(List<String> args) =>
      CliRunner(logger: Logger(useColors: false)).run([...args, '-y']);

  test('group_by_file from the config file is honoured', () async {
    _write(project, 'l10n_extractor.yaml', '''
locales:
  - en
source_locale: en
output_dir: assets/translations
group_by_file: true
''');

    await run(['extract', project.path]);

    final json = jsonDecode(
      File(p.join(project.path, 'assets/translations/en.json'))
          .readAsStringSync(),
    ) as Map<String, dynamic>;

    expect(json, {
      'login_page': {'sign_in': 'Sign in'}
    });
  });

  test('an explicit flag still wins over the config file', () async {
    _write(project, 'l10n_extractor.yaml', '''
locales:
  - en
source_locale: en
output_dir: assets/translations
group_by_file: true
''');

    await run(['extract', project.path, '--no-group-by-file']);

    final json = jsonDecode(
      File(p.join(project.path, 'assets/translations/en.json'))
          .readAsStringSync(),
    ) as Map<String, dynamic>;

    expect(json, {'sign_in': 'Sign in'});
  });
}

void _write(Directory root, String relative, String contents) {
  final file = File(p.join(root.path, relative));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(contents);
}
