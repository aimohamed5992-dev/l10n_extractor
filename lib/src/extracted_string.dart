/// A single translatable string found in the source code.
class ExtractedString {
  ExtractedString({
    required this.value,
    required this.file,
    required this.line,
    required this.column,
    this.placeholders = const [],
  });

  /// The text as it should appear in the translation file. Interpolations are
  /// already normalized to `{placeholder}`.
  final String value;

  /// Path of the file the string was found in, relative to the project root.
  final String file;
  final int line;
  final int column;

  /// Named placeholders in [value], in order of appearance.
  final List<String> placeholders;

  bool get hasPlaceholders => placeholders.isNotEmpty;

  String get location => '$file:$line:$column';

  @override
  String toString() => '$location -> "$value"';
}

/// A [ExtractedString] after a key has been assigned to it. The same key can be
/// shared by several occurrences of the same text.
class KeyedString {
  KeyedString(
      {required this.key, required this.value, required this.occurrences});

  final String key;
  final String value;
  final List<ExtractedString> occurrences;

  List<String> get placeholders => occurrences.first.placeholders;
}
