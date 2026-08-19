/// Heuristics that decide whether a raw string literal is worth translating.
class StringFilters {
  StringFilters({
    this.minLength = 2,
    this.ignorePatterns = const [],
  });

  final int minLength;
  final List<RegExp> ignorePatterns;

  // Any Latin, Arabic, Cyrillic, Hebrew, Greek or CJK letter.
  static final _hasLetter = RegExp(
    r'[a-zA-Z؀-ۿЀ-ӿ֐-׿Ͱ-Ͽ一-鿿぀-ヿ]',
  );
  static final _url = RegExp(
      r'^(https?://|www\.|mailto:|tel:|ftp://|[a-z]+://)',
      caseSensitive: false);
  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');
  static final _hexColor = RegExp(r'^#?(0x)?[0-9a-fA-F]{3,8}$');
  static final _assetPath = RegExp(
    r'\.(png|jpe?g|gif|svg|webp|json|ya?ml|ttf|otf|mp[34]|wav|lottie|riv|dart|html|css|db|sql|pdf)$',
    caseSensitive: false,
  );
  static final _identifierLike = RegExp(r'^[A-Za-z0-9_\-./]+$');
  static final _dateOrNumberFormat = RegExp(r'^[dMyHhmsSaEz#0,.:/\- ]+$');

  static final _placeholder = RegExp(r'\{[^}]*\}');

  /// Returns `true` when [raw] looks like user-facing copy.
  ///
  /// Placeholders are removed before judging, so `'$baseUrl/cars/$id'` is still
  /// recognised as a URL and `'$value'` as no text at all.
  bool isTranslatable(String raw) {
    if (raw.trim().length < minLength) return false;

    final value = raw.replaceAll(_placeholder, '').trim();
    if (value.isEmpty) return false;
    if (!_hasLetter.hasMatch(value)) return false;
    if (_url.hasMatch(value)) return false;
    if (_email.hasMatch(value)) return false;
    if (_hexColor.hasMatch(value)) return false;
    if (_assetPath.hasMatch(value)) return false;
    if (value.startsWith('assets/') ||
        value.startsWith('packages/') ||
        value.startsWith('/')) {
      return false;
    }
    // Formats such as "dd/MM/yyyy" or "HH:mm".
    if (!value.contains(' ') &&
        _dateOrNumberFormat.hasMatch(value) &&
        value.length <= 12) {
      return false;
    }
    // Identifiers, route names, mime types, keys: "user_name", "app.title",
    // "image/png". A plain word like "Login" is kept.
    if (!value.contains(' ') &&
        _identifierLike.hasMatch(value) &&
        (value.contains('_') ||
            value.contains('.') ||
            value.contains('/') ||
            value.contains('-'))) {
      return false;
    }
    for (final pattern in ignorePatterns) {
      if (pattern.hasMatch(raw.trim())) return false;
    }
    return true;
  }
}
