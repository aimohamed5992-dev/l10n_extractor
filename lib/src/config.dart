import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Output file format for the generated translation files.
enum OutputFormat {
  /// One flat/nested JSON file per locale (easy_localization, flutter_i18n...).
  json,

  /// One `.arb` file per locale (flutter_localizations / intl codegen).
  arb;

  static OutputFormat parse(String value) {
    return OutputFormat.values.firstWhere(
      (f) => f.name == value.toLowerCase(),
      orElse: () => throw FormatException(
          'Unknown format "$value". Use one of: json, arb.'),
    );
  }
}

/// Casing used when a key is derived from the string content.
enum KeyStyle {
  snake,
  camel;

  static KeyStyle parse(String value) {
    return KeyStyle.values.firstWhere(
      (s) => s.name == value.toLowerCase(),
      orElse: () => throw FormatException(
          'Unknown key style "$value". Use one of: snake, camel.'),
    );
  }
}

/// Everything the extractor needs for a single run.
///
/// Values are resolved in this order: CLI flags > `l10n_extractor.yaml` >
/// built-in defaults.
class ExtractorConfig {
  ExtractorConfig({
    required this.projectRoot,
    required this.include,
    required this.exclude,
    required this.locales,
    required this.outputDir,
    this.sourceLocale,
    this.format = OutputFormat.json,
    this.keyStyle = KeyStyle.snake,
    this.groupByFile = false,
    this.includeInterpolations = true,
    this.keysClassPath,
    this.prune = false,
    this.dryRun = false,
    this.minLength = 2,
    this.maxKeyWords = 6,
    this.ignoreMapKeys = true,
    Set<String>? ignoreFunctions,
    Set<String>? ignoreNamedArguments,
    List<String>? ignorePatterns,
    this.reportPath,
  })  : ignoreFunctions = ignoreFunctions ?? defaultIgnoreFunctions,
        ignoreNamedArguments =
            ignoreNamedArguments ?? defaultIgnoreNamedArguments,
        ignorePatterns = [
          for (final pattern in ignorePatterns ?? const <String>[])
            RegExp(pattern),
        ];

  /// Root of the project being scanned (used to resolve every relative path).
  final String projectRoot;

  /// Directories or files to scan, relative to [projectRoot].
  final List<String> include;

  /// Glob-ish substrings; any file whose relative path matches is skipped.
  final List<String> exclude;

  /// Locale codes to generate files for, e.g. `['en', 'ar']`.
  final List<String> locales;

  /// Locale that keeps the original text as its value. All other locales are
  /// written with an empty string so a translator can fill them in.
  final String? sourceLocale;

  final String outputDir;
  final OutputFormat format;
  final KeyStyle keyStyle;

  /// Nest keys under the file they came from (`login_page.sign_in`).
  final bool groupByFile;

  /// Extract `'Hello $name'` as `Hello {name}` instead of skipping it.
  final bool includeInterpolations;

  /// When set, a `LocaleKeys` Dart class is generated at this path.
  final String? keysClassPath;

  /// Delete keys that are no longer present in the source code.
  final bool prune;

  /// Report what would change without touching any file.
  final bool dryRun;

  final int minLength;
  final int maxKeyWords;
  final bool ignoreMapKeys;
  final Set<String> ignoreFunctions;
  final Set<String> ignoreNamedArguments;
  final List<RegExp> ignorePatterns;
  final String? reportPath;

  static const defaultIgnoreFunctions = <String>{
    'print',
    'debugPrint',
    'log',
    'assert',
    'Key',
    'ValueKey',
    'GlobalObjectKey',
    'PageStorageKey',
    'RegExp',
    'Uri',
    'DateFormat',
    'NumberFormat',
    'Image',
    'AssetImage',
    'ExactAssetImage',
    'NetworkImage',
    'FontFeature',
    'MethodChannel',
    'EventChannel',
    'rootBundle',
    'pushNamed',
    'pushReplacementNamed',
    'pushNamedAndRemoveUntil',
    'popAndPushNamed',
    'jsonDecode',
    'jsonEncode',
    'setString',
    'getString',
    'tr',
    'plural',
    'translate',
  };

  static const defaultIgnoreNamedArguments = <String>{
    'key',
    'package',
    'fontFamily',
    'debugLabel',
    'restorationId',
    'routeName',
    'initialRoute',
    'heroTag',
    'tag',
    'name',
    'id',
  };

  static const defaultExclude = <String>[
    '.dart_tool/',
    'build/',
    '.git/',
    '.g.dart',
    '.freezed.dart',
    '.gr.dart',
    '.gen.dart',
    '.mocks.dart',
    '.pb.dart',
    'generated/',
    'l10n_extractor.dart',
  ];

  static const configFileName = 'l10n_extractor.yaml';

  String resolve(String relative) => p.normalize(p.join(projectRoot, relative));

  /// Reads `l10n_extractor.yaml` from [projectRoot], returning an empty map
  /// when the file does not exist.
  static Map<String, dynamic> readYaml(String projectRoot) {
    final file = File(p.join(projectRoot, configFileName));
    if (!file.existsSync()) return const {};
    final parsed = loadYaml(file.readAsStringSync());
    if (parsed is! YamlMap) return const {};
    return _toPlainMap(parsed);
  }

  static Map<String, dynamic> _toPlainMap(YamlMap map) {
    return map.map((key, value) => MapEntry('$key', _toPlain(value)));
  }

  static dynamic _toPlain(dynamic value) {
    if (value is YamlMap) return _toPlainMap(value);
    if (value is YamlList) return value.map(_toPlain).toList();
    return value;
  }

  /// The default sample config written by `l10n_extractor init`.
  static String sampleYaml(
          List<String> locales, String outputDir, OutputFormat format) =>
      '''
# Configuration for the l10n_extractor CLI.
# Run `dart run l10n_extractor extract` to regenerate the translation files.

# Folders (or single files) that get scanned for hardcoded strings.
include:
  - lib

# Any file whose path contains one of these fragments is skipped.
exclude:
${ExtractorConfig.defaultExclude.map((e) => '  - $e').join('\n')}

# Locale files to generate.
locales:
${locales.map((l) => '  - $l').join('\n')}

# Locale that keeps the original text as its value. Leave empty to write every
# locale with an empty string "".
source_locale: ${locales.isEmpty ? '' : locales.first}

# json | arb
format: ${format.name}
output_dir: $outputDir

# snake | camel
key_style: snake
# Nest keys under the file they came from, e.g. login_page.sign_in
group_by_file: false
# Turn 'Hello \$name' into "Hello {name}" instead of skipping it.
include_interpolations: true
# Generate a Dart class of key constants. Comment out to disable.
keys_class: lib/generated/locale_keys.g.dart

# Heuristics.
min_length: 2
max_key_words: 6
ignore_map_keys: true

# Extra regular expressions; a string matching any of them is never extracted.
ignore_patterns:
  - '^[A-Z0-9_]+\$'
''';
}
