import 'package:path/path.dart' as p;

import 'config.dart';
import 'extracted_string.dart';

/// Turns extracted strings into stable, unique translation keys.
class KeyGenerator {
  KeyGenerator({
    this.style = KeyStyle.snake,
    this.groupByFile = false,
    this.maxWords = 6,
    this.separator = '.',
  });

  final KeyStyle style;
  final bool groupByFile;
  final int maxWords;

  /// Joins the file prefix and the key when [groupByFile] is on. ARB keys have
  /// to stay plain identifiers, so the writer passes `_` for that format.
  final String separator;

  /// Groups identical strings together and assigns one key per unique value.
  ///
  /// [existingKeysByValue] lets a previous run's key win over a freshly derived
  /// one, so hand-edited key names survive re-runs.
  List<KeyedString> assign(
    List<ExtractedString> strings, {
    Map<String, String> existingKeysByValue = const {},
  }) {
    final grouped = <String, List<ExtractedString>>{};
    for (final string in strings) {
      grouped.putIfAbsent(_groupId(string), () => []).add(string);
    }

    final used = <String>{};
    final result = <KeyedString>[];
    for (final entry in grouped.entries) {
      final occurrences = entry.value;
      final value = occurrences.first.value;
      final existing = existingKeysByValue[value];
      final key = existing != null && !used.contains(existing)
          ? existing
          : _unique(_buildKey(value, occurrences.first.file), used);
      used.add(key);
      result.add(KeyedString(key: key, value: value, occurrences: occurrences));
    }

    result.sort((a, b) => a.key.compareTo(b.key));
    return result;
  }

  /// Identical text in different files stays separate when grouping by file.
  String _groupId(ExtractedString string) =>
      groupByFile ? '${string.file} ${string.value}' : string.value;

  String _buildKey(String value, String file) {
    final base = _slug(value);
    final name = base.isEmpty ? 'text_${_hash(value)}' : base;
    final cased = style == KeyStyle.camel ? _toCamel(name) : name;
    if (!groupByFile) return cased;
    final prefix = _slug(p.basenameWithoutExtension(file));
    final prefixed = style == KeyStyle.camel ? _toCamel(prefix) : prefix;
    return prefixed.isEmpty ? cased : '$prefixed$separator$cased';
  }

  String _slug(String value) {
    var text = value.toLowerCase();
    // Placeholders never contribute to the key.
    text = text.replaceAll(RegExp(r'\{[^}]*\}'), ' ');
    text = text.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    if (text.isEmpty) return '';
    final words =
        text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(maxWords);
    var slug = words.join('_');
    if (RegExp(r'^[0-9]').hasMatch(slug)) slug = 'n_$slug';
    return slug;
  }

  String _toCamel(String snake) {
    final parts = snake.split('_').where((part) => part.isNotEmpty).toList();
    if (parts.isEmpty) return snake;
    return parts.first +
        parts.skip(1).map((w) => w[0].toUpperCase() + w.substring(1)).join();
  }

  String _unique(String key, Set<String> used) {
    if (!used.contains(key)) return key;
    final separator = style == KeyStyle.camel ? '' : '_';
    var index = 2;
    while (used.contains('$key$separator$index')) {
      index++;
    }
    return '$key$separator$index';
  }

  /// Short deterministic hash, used when a string has no ASCII characters
  /// (e.g. it is already written in Arabic).
  static String _hash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0').substring(0, 6);
  }
}
