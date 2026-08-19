import 'package:l10n_extractor/l10n_extractor.dart';
import 'package:test/test.dart';

DartStringScanner buildScanner({bool includeInterpolations = true}) {
  return DartStringScanner(
    filters: StringFilters(),
    ignoreFunctions: ExtractorConfig.defaultIgnoreFunctions,
    ignoreNamedArguments: ExtractorConfig.defaultIgnoreNamedArguments,
    includeInterpolations: includeInterpolations,
  );
}

List<String> valuesOf(String source, {bool includeInterpolations = true}) {
  final result = buildScanner(includeInterpolations: includeInterpolations)
      .scan(source: source, relativePath: 'lib/sample.dart');
  return result.strings.map((s) => s.value).toList();
}

void main() {
  group('DartStringScanner', () {
    test('extracts user-facing text', () {
      final values = valuesOf('''
        Widget build() => Text('Sign in');
      ''');
      expect(values, ['Sign in']);
    });

    test('ignores imports, annotations and part directives', () {
      final values = valuesOf('''
        import 'package:flutter/material.dart';
        part 'sample.g.dart';

        @JsonKey(name: 'created at')
        const x = 1;
      ''');
      expect(values, isEmpty);
    });

    test('ignores asset paths, urls, emails and identifiers', () {
      final values = valuesOf('''
        const a = 'assets/images/logo.png';
        const b = 'https://example.com/docs';
        const c = 'user_name';
        const d = 'image/png';
        const e = 'name@example.com';
        const f = '#FF00AA';
      ''');
      expect(values, isEmpty);
    });

    test('ignores arguments of non user-facing calls', () {
      final values = valuesOf('''
        void run() {
          debugPrint('login tapped');
          Navigator.pushNamed(context, '/home');
          final key = const ValueKey('column key');
          final re = RegExp('a valid pattern');
        }
      ''');
      expect(values, isEmpty);
    });

    test('ignores named arguments on the ignore list', () {
      final values = valuesOf('''
        Widget build() => Column(
          key: const Key('main column'),
          children: [Text('Hello there')],
        );
      ''');
      expect(values, ['Hello there']);
    });

    test('ignores map keys but keeps map values', () {
      final values = valuesOf('''
        const payload = {'user_id': 12, 'label': 'Total price'};
      ''');
      expect(values, ['Total price']);
    });

    test('ignores switch case values', () {
      final values = valuesOf('''
        String label(String status) {
          switch (status) {
            case 'pending review':
              return 'Waiting for review';
            default:
              return 'Unknown';
          }
        }
      ''');
      expect(values, ['Waiting for review', 'Unknown']);
    });

    test('ignores assert messages', () {
      final values = valuesOf('''
        void run(String status) {
          assert(status.isNotEmpty, 'status must not be empty');
        }
      ''');
      expect(values, isEmpty);
    });

    test('ignores index keys and equality comparisons', () {
      final values = valuesOf('''
        String label(Map data) {
          if (data['status'] == 'pending') return 'Waiting for approval';
          return data['name'];
        }
      ''');
      expect(values, ['Waiting for approval']);
    });

    test('ignores strings that are only a placeholder or a url template', () {
      final values = valuesOf(
        r"void run(String v, String baseUrl, String id) {"
        r"  final a = '$v';"
        r"  final b = '$baseUrl/cars/$id/status';"
        r"  final c = 'You have $v points';"
        r"}",
      );
      expect(values, ['You have {v} points']);
    });

    test('ignores strings already localized', () {
      final values = valuesOf('''
        Widget build() => Text('already_a_key'.tr());
      ''');
      expect(values, isEmpty);
    });

    test('turns interpolation into named placeholders', () {
      final result = buildScanner().scan(
        source: r'''
          Widget build() => Text('Hello $userName, you have ${cart.count} items');
        ''',
        relativePath: 'lib/sample.dart',
      );
      expect(result.strings.single.value,
          'Hello {userName}, you have {count} items');
      expect(result.strings.single.placeholders, ['userName', 'count']);
    });

    test('can skip interpolated strings entirely', () {
      final values = valuesOf(
        r"Widget build() => Text('Hi $name');",
        includeInterpolations: false,
      );
      expect(values, isEmpty);
    });

    test('joins adjacent string literals', () {
      final values = valuesOf('''
        const message = 'This action is permanent. '
            'It cannot be undone.';
      ''');
      expect(values, ['This action is permanent. It cannot be undone.']);
    });

    test('records the location of every occurrence', () {
      final result = buildScanner().scan(
        source: "const a = 'Save changes';",
        relativePath: 'lib/sample.dart',
      );
      expect(result.strings.single.location, 'lib/sample.dart:1:11');
    });

    test('reports unparsable sources instead of throwing', () {
      final result = buildScanner()
          .scan(source: 'class {{{', relativePath: 'lib/broken.dart');
      expect(result.strings, isEmpty);
    });
  });
}
