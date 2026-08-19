/// Extract hardcoded strings from a Dart/Flutter project into translation files.
///
/// The public surface is small on purpose: the CLI in `bin/` is the intended
/// entry point, but every piece is exported so it can be embedded in your own
/// tooling or tested directly.
library;

export 'src/cli_runner.dart';
export 'src/config.dart';
export 'src/dart_string_scanner.dart';
export 'src/extracted_string.dart';
export 'src/extractor.dart';
export 'src/key_generator.dart';
export 'src/keys_class_writer.dart';
export 'src/logger.dart';
export 'src/string_filters.dart';
export 'src/translation_writer.dart';
