import 'package:l10n_extractor/l10n_extractor.dart';
import 'package:test/test.dart';

ExtractedString string(String value, {String file = 'lib/login_page.dart'}) =>
    ExtractedString(value: value, file: file, line: 1, column: 1);

void main() {
  group('KeyGenerator', () {
    test('derives a snake_case key from the text', () {
      final keyed = KeyGenerator().assign([string('Sign in to your account')]);
      expect(keyed.single.key, 'sign_in_to_your_account');
    });

    test('caps the key at maxWords words', () {
      final keyed = KeyGenerator(maxWords: 3)
          .assign([string('Deleting your account is permanent')]);
      expect(keyed.single.key, 'deleting_your_account');
    });

    test('supports camelCase keys', () {
      final keyed =
          KeyGenerator(style: KeyStyle.camel).assign([string('Log out')]);
      expect(keyed.single.key, 'logOut');
    });

    test('groups identical strings into one key with every occurrence', () {
      final keyed = KeyGenerator().assign([
        string('Welcome back'),
        string('Welcome back', file: 'lib/home_page.dart'),
      ]);
      expect(keyed, hasLength(1));
      expect(keyed.single.occurrences, hasLength(2));
    });

    test('prefixes keys with the file when grouping by file', () {
      final keyed = KeyGenerator(groupByFile: true).assign([
        string('Save'),
        string('Save', file: 'lib/home_page.dart'),
      ]);
      expect(keyed.map((k) => k.key), ['home_page.save', 'login_page.save']);
    });

    test('uses the configured separator for the file prefix', () {
      final keyed = KeyGenerator(groupByFile: true, separator: '_')
          .assign([string('Save')]);
      expect(keyed.single.key, 'login_page_save');
    });

    test('disambiguates two different strings with the same slug', () {
      final keyed =
          KeyGenerator().assign([string('Sign in'), string('sign in!')]);
      expect(keyed.map((k) => k.key), ['sign_in', 'sign_in_2']);
    });

    test('falls back to a stable hash for non-latin text', () {
      final first = KeyGenerator().assign([string('حساب جديد')]).single.key;
      final second = KeyGenerator().assign([string('حساب جديد')]).single.key;
      expect(first, startsWith('text_'));
      expect(first, second);
    });

    test('placeholders do not leak into the key', () {
      final keyed = KeyGenerator().assign([
        ExtractedString(
          value: 'Hello {name}, welcome',
          file: 'lib/a.dart',
          line: 1,
          column: 1,
          placeholders: ['name'],
        ),
      ]);
      expect(keyed.single.key, 'hello_welcome');
    });

    test('reuses a key that already exists for the same value', () {
      final keyed = KeyGenerator().assign(
        [string('Sign in')],
        existingKeysByValue: {'Sign in': 'auth_login_button'},
      );
      expect(keyed.single.key, 'auth_login_button');
    });

    test('prefixes keys that would start with a digit', () {
      final keyed = KeyGenerator().assign([string('3 items left')]);
      expect(keyed.single.key, 'n_3_items_left');
    });
  });
}
