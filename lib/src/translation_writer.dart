import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'config.dart';
import 'extracted_string.dart';

/// What happened to one locale file during a run.
class LocaleWriteResult {
  LocaleWriteResult({
    required this.locale,
    required this.path,
    required this.added,
    required this.existing,
    required this.pruned,
    required this.created,
  });

  final String locale;
  final String path;
  final int added;
  final int existing;
  final int pruned;
  final bool created;
}

/// Reads, merges and writes the per-locale translation files.
///
/// Existing translations are never overwritten: a key that is already present
/// keeps its current value, and only missing keys are appended.
class TranslationWriter {
  TranslationWriter(this.config);

  final ExtractorConfig config;

  String fileFor(String locale) {
    final directory = config.resolve(config.outputDir);
    return switch (config.format) {
      OutputFormat.json => p.join(directory, '$locale.json'),
      OutputFormat.arb => p.join(directory, 'app_$locale.arb'),
    };
  }

  /// Flat `key -> value` map of an existing locale file (metadata excluded).
  Map<String, String> readExisting(String locale) {
    final file = File(fileFor(locale));
    if (!file.existsSync()) return {};
    try {
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is! Map) return {};
      final flat = <String, String>{};
      _flatten(decoded.cast<String, dynamic>(), '', flat);
      return flat;
    } on FormatException {
      return {};
    }
  }

  /// Existing `value -> key` map for the source locale, so previously assigned
  /// keys stay stable across runs.
  Map<String, String> existingKeysByValue() {
    final locale = config.sourceLocale;
    if (locale == null) return {};
    final byValue = <String, String>{};
    readExisting(locale).forEach((key, value) {
      if (value.isNotEmpty) byValue.putIfAbsent(value, () => key);
    });
    return byValue;
  }

  List<LocaleWriteResult> writeAll(List<KeyedString> keyed) {
    return [for (final locale in config.locales) _writeLocale(locale, keyed)];
  }

  LocaleWriteResult _writeLocale(String locale, List<KeyedString> keyed) {
    final path = fileFor(locale);
    final file = File(path);
    final created = !file.existsSync();
    final existing = readExisting(locale);
    final isSource = locale == config.sourceLocale;

    final merged = <String, String>{};
    var added = 0;
    var kept = 0;

    if (!config.prune) {
      merged.addAll(existing);
      kept = existing.length;
    }

    for (final entry in keyed) {
      final current = existing[entry.key];
      if (current != null) {
        // Keep whatever a translator already typed; only backfill an empty
        // source-locale value.
        merged[entry.key] = current.isEmpty && isSource ? entry.value : current;
        if (config.prune) kept++;
      } else {
        merged[entry.key] = isSource ? entry.value : '';
        added++;
      }
    }

    final pruned = config.prune
        ? existing.keys.where((key) => !merged.containsKey(key)).length
        : 0;

    if (!config.dryRun) {
      final directory = Directory(p.dirname(path));
      if (!directory.existsSync()) directory.createSync(recursive: true);
      file.writeAsStringSync(_encode(locale, merged, keyed));
    }

    return LocaleWriteResult(
      locale: locale,
      path: path,
      added: added,
      existing: kept,
      pruned: pruned,
      created: created,
    );
  }

  String _encode(
      String locale, Map<String, String> values, List<KeyedString> keyed) {
    final encoder = const JsonEncoder.withIndent('  ');
    final sortedKeys = values.keys.toList()..sort();

    if (config.format == OutputFormat.arb) {
      final placeholdersByKey = {
        for (final entry in keyed)
          if (entry.placeholders.isNotEmpty) entry.key: entry.placeholders,
      };
      final output = <String, dynamic>{'@@locale': locale};
      for (final key in sortedKeys) {
        output[key] = values[key];
        final placeholders = placeholdersByKey[key];
        if (placeholders != null) {
          output['@$key'] = {
            'placeholders': {
              for (final name in placeholders) name: {'type': 'String'},
            },
          };
        }
      }
      return '${encoder.convert(output)}\n';
    }

    final output = <String, dynamic>{};
    for (final key in sortedKeys) {
      _put(output, key, values[key]!);
    }
    return '${encoder.convert(output)}\n';
  }

  /// `a.b.c` becomes nested maps when grouping by file, and stays a literal key
  /// otherwise.
  void _put(Map<String, dynamic> target, String key, String value) {
    if (!config.groupByFile || !key.contains('.')) {
      target[key] = value;
      return;
    }
    final segments = key.split('.');
    var node = target;
    for (var i = 0; i < segments.length - 1; i++) {
      final child = node[segments[i]];
      if (child is Map<String, dynamic>) {
        node = child;
      } else {
        final created = <String, dynamic>{};
        node[segments[i]] = created;
        node = created;
      }
    }
    node[segments.last] = value;
  }

  void _flatten(
      Map<String, dynamic> source, String prefix, Map<String, String> out) {
    source.forEach((key, value) {
      // ARB metadata (`@@locale`, `@myKey`) is not a translation.
      if (key.startsWith('@')) return;
      final path = prefix.isEmpty ? key : '$prefix.$key';
      if (value is Map) {
        _flatten(value.cast<String, dynamic>(), path, out);
      } else if (value is String) {
        out[path] = value;
      }
    });
  }
}
