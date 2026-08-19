import 'dart:io';

/// Tiny console logger with optional ANSI colors.
class Logger {
  Logger({bool? useColors, this.verbose = false})
      : _colors = useColors ?? stdout.supportsAnsiEscapes;

  final bool _colors;
  final bool verbose;

  String _wrap(String text, String code) =>
      _colors ? '\x1B[${code}m$text\x1B[0m' : text;

  String bold(String text) => _wrap(text, '1');
  String dim(String text) => _wrap(text, '2');
  String cyan(String text) => _wrap(text, '36');
  String green(String text) => _wrap(text, '32');
  String yellow(String text) => _wrap(text, '33');
  String red(String text) => _wrap(text, '31');

  void info(String message) => stdout.writeln(message);
  void detail(String message) {
    if (verbose) stdout.writeln(dim(message));
  }

  void success(String message) => stdout.writeln('${green('✓')} $message');
  void warn(String message) => stdout.writeln('${yellow('!')} $message');
  void error(String message) => stderr.writeln('${red('✗')} $message');
  void blank() => stdout.writeln();
}
