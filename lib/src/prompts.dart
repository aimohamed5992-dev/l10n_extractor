import 'dart:io';

import 'config.dart';
import 'logger.dart';

/// Thrown when the user cancels a prompt (Ctrl-D / closed stdin).
class PromptAborted implements Exception {
  const PromptAborted();
}

/// Small stdin helpers for the interactive flow.
class Prompts {
  Prompts._();

  static final Logger _logger = Logger();

  /// Prompts are only shown on a real terminal, unless [force] was set by the
  /// `--interactive` flag (useful for piping answers in from a script).
  static bool force = false;

  static bool get isInteractive {
    if (force) return true;
    try {
      return stdin.hasTerminal;
    } on Object {
      return false;
    }
  }

  /// Reads one line, treating end-of-input as a cancellation instead of
  /// silently accepting the default.
  static String _readLine() {
    final line = stdin.readLineSync();
    if (line == null) throw const PromptAborted();
    return line;
  }

  static String ask(String question, {String? defaultValue}) {
    final suffix =
        defaultValue == null ? '' : ' ${_logger.dim('[$defaultValue]')}';
    stdout.write('${_logger.cyan('?')} $question$suffix: ');
    final answer = _readLine().trim();
    return answer.isEmpty ? (defaultValue ?? '') : answer;
  }

  static bool confirm(String question, {bool defaultValue = true}) {
    final hint = defaultValue ? 'Y/n' : 'y/N';
    stdout.write('${_logger.cyan('?')} $question ${_logger.dim('($hint)')} ');
    final answer = _readLine().trim().toLowerCase();
    if (answer.isEmpty) return defaultValue;
    return answer == 'y' || answer == 'yes';
  }

  /// Asks for the locale list, e.g. `en, ar, fr`.
  static List<String> askLocales() {
    while (true) {
      final answer = ask('Which locales do you need? (comma separated)',
          defaultValue: 'en, ar');
      final locales = answer
          .split(RegExp(r'[,\s]+'))
          .map((code) => code.trim())
          .where((code) => code.isNotEmpty)
          .toList();
      final invalid =
          locales.where((code) => !_localePattern.hasMatch(code)).toList();
      if (locales.isEmpty) {
        _logger.warn('Enter at least one locale code.');
        continue;
      }
      if (invalid.isNotEmpty) {
        _logger.warn(
            'Not valid locale codes: ${invalid.join(', ')} (expected en, ar, pt_BR ...)');
        continue;
      }
      return locales;
    }
  }

  static OutputFormat askFormat(OutputFormat defaultValue) {
    while (true) {
      final answer =
          ask('Output format (json / arb)', defaultValue: defaultValue.name);
      try {
        return OutputFormat.parse(answer);
      } on FormatException catch (error) {
        _logger.warn(error.message);
      }
    }
  }

  static String askOutputDir(String defaultValue) =>
      ask('Where should the locale files go?', defaultValue: defaultValue);

  /// The source locale keeps the original text; every other locale is written
  /// with an empty string. An empty answer means "all locales empty".
  static String? askSourceLocale(List<String> locales) {
    while (true) {
      final answer = ask(
        'Which locale holds the original text? (empty = write "" everywhere)',
        defaultValue: locales.first,
      );
      if (answer.isEmpty || answer == '-' || answer.toLowerCase() == 'none') {
        return null;
      }
      if (locales.contains(answer)) return answer;
      _logger.warn('Pick one of: ${locales.join(', ')} — or leave it empty.');
    }
  }

  static final _localePattern =
      RegExp(r'^[a-zA-Z]{2,3}([_-][a-zA-Z0-9]{2,4})?$');
}
