import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'config.dart';
import 'dart_string_scanner.dart';
import 'extracted_string.dart';
import 'key_generator.dart';
import 'keys_class_writer.dart';
import 'string_filters.dart';
import 'translation_writer.dart';

/// Everything a single extraction produced.
class ExtractionResult {
  ExtractionResult({
    required this.scannedFiles,
    required this.skippedStrings,
    required this.unparsableFiles,
    required this.keyed,
    required this.locales,
  });

  final int scannedFiles;
  final int skippedStrings;
  final List<String> unparsableFiles;
  final List<KeyedString> keyed;
  final List<LocaleWriteResult> locales;

  int get totalOccurrences =>
      keyed.fold(0, (sum, entry) => sum + entry.occurrences.length);
  int get newKeys => locales.isEmpty ? keyed.length : locales.first.added;
}

/// Walks the project, scans every Dart file and writes the locale files.
class Extractor {
  Extractor(this.config);

  final ExtractorConfig config;

  ExtractionResult run() {
    final files = discoverFiles();
    final scanner = DartStringScanner(
      filters: StringFilters(
        minLength: config.minLength,
        ignorePatterns: config.ignorePatterns,
      ),
      ignoreFunctions: config.ignoreFunctions,
      ignoreNamedArguments: config.ignoreNamedArguments,
      ignoreMapKeys: config.ignoreMapKeys,
      includeInterpolations: config.includeInterpolations,
    );

    final strings = <ExtractedString>[];
    final unparsable = <String>[];
    var skipped = 0;

    for (final file in files) {
      final relative = p.relative(file.path, from: config.projectRoot);
      final result =
          scanner.scan(source: file.readAsStringSync(), relativePath: relative);
      if (result.parseFailed) {
        unparsable.add(relative);
        continue;
      }
      strings.addAll(result.strings);
      skipped += result.skipped;
    }

    final writer = TranslationWriter(config);
    final keyed = KeyGenerator(
      style: config.keyStyle,
      groupByFile: config.groupByFile,
      maxWords: config.maxKeyWords,
      separator: config.format == OutputFormat.arb ? '_' : '.',
    ).assign(strings, existingKeysByValue: writer.existingKeysByValue());

    final localeResults = writer.writeAll(keyed);

    if (!config.dryRun) {
      final keysClassPath = config.keysClassPath;
      if (keysClassPath != null && keysClassPath.isNotEmpty) {
        KeysClassWriter().write(config.resolve(keysClassPath), keyed);
      }
    }

    // The report describes what a run would do, so it is written on a dry run
    // too — that is the only way to inspect the result without touching the
    // project.
    final reportPath = config.reportPath;
    if (reportPath != null && reportPath.isNotEmpty) {
      _writeReport(config.resolve(reportPath), keyed);
    }

    return ExtractionResult(
      scannedFiles: files.length,
      skippedStrings: skipped,
      unparsableFiles: unparsable,
      keyed: keyed,
      locales: localeResults,
    );
  }

  /// All `.dart` files under [ExtractorConfig.include] that survive the exclude
  /// list, sorted for deterministic output.
  List<File> discoverFiles() {
    final files = <String, File>{};
    for (final target in config.include) {
      final resolved = config.resolve(target);
      final directory = Directory(resolved);
      final file = File(resolved);
      if (directory.existsSync()) {
        for (final entity
            in directory.listSync(recursive: true, followLinks: false)) {
          if (entity is File &&
              entity.path.endsWith('.dart') &&
              !_isExcluded(entity.path)) {
            files[entity.path] = entity;
          }
        }
      } else if (file.existsSync() &&
          file.path.endsWith('.dart') &&
          !_isExcluded(file.path)) {
        files[file.path] = file;
      }
    }
    final sorted = files.values.toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return sorted;
  }

  bool _isExcluded(String absolutePath) {
    final relative = p.relative(absolutePath, from: config.projectRoot);
    final normalized = p.posix.joinAll(p.split(relative));
    // Never treat the generated output as input.
    final output = p.posix.joinAll(p.split(config.outputDir));
    if (normalized.startsWith('$output/')) return true;
    return config.exclude.any((fragment) => normalized.contains(fragment));
  }

  void _writeReport(String path, List<KeyedString> keyed) {
    final report = {
      'generatedAt': DateTime.now().toIso8601String(),
      'keys': [
        for (final entry in keyed)
          {
            'key': entry.key,
            'value': entry.value,
            if (entry.placeholders.isNotEmpty)
              'placeholders': entry.placeholders,
            'occurrences': [for (final o in entry.occurrences) o.location],
          },
      ],
    };
    final file = File(path);
    final directory = Directory(p.dirname(path));
    if (!directory.existsSync()) directory.createSync(recursive: true);
    file.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(report)}\n');
  }
}
