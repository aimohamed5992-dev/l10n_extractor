import 'dart:io';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;

import 'config.dart';
import 'extractor.dart';
import 'logger.dart';
import 'prompts.dart';
import 'translation_writer.dart';

/// Entry point behind `bin/l10n_extractor.dart`.
class CliRunner {
  CliRunner({Logger? logger}) : logger = logger ?? Logger();

  final Logger logger;

  /// Kept in sync with `pubspec.yaml` by a test — see
  /// `test/cli_runner_test.dart`.
  static const version = '0.1.4';

  Future<int> run(List<String> arguments) async {
    final parser = _buildParser();
    final ArgResults results;
    try {
      results = parser.parse(arguments);
    } on FormatException catch (error) {
      logger.error(error.message);
      _printUsage(parser);
      return 64;
    }

    Prompts.force = results['interactive'] as bool;

    if (results['version'] as bool) {
      logger.info('l10n_extractor $version');
      return 0;
    }

    final command = results.rest.isEmpty ? 'extract' : results.rest.first;
    if (results['help'] as bool || command == 'help') {
      _printUsage(parser);
      return 0;
    }

    final positional = results.rest.skip(1).toList();
    try {
      return switch (command) {
        'extract' => _extract(results, positional),
        'init' => _init(results),
        _ => _unknown(command, parser),
      };
    } on PromptAborted {
      logger.blank();
      logger.warn('Aborted — nothing was written.');
      return 130;
    } on FormatException catch (error) {
      logger.error(error.message);
      return 64;
    } on FileSystemException catch (error) {
      logger.error('${error.message}: ${error.path}');
      return 66;
    }
  }

  int _unknown(String command, ArgParser parser) {
    logger.error('Unknown command "$command".');
    _printUsage(parser);
    return 64;
  }

  // --------------------------------------------------------------- commands

  int _extract(ArgResults results, List<String> positional) {
    final projectRoot = p.normalize(
      p.absolute(positional.isNotEmpty
          ? positional.first
          : (results['path'] as String)),
    );
    if (!Directory(projectRoot).existsSync()) {
      logger.error('Directory not found: $projectRoot');
      return 66;
    }

    final yaml = ExtractorConfig.readYaml(projectRoot);
    final interactive = !(results['yes'] as bool) && Prompts.isInteractive;

    var locales = _stringList(results['locale']) ?? _yamlList(yaml['locales']);
    var format = _parseFormat(results['format'] as String?) ??
        _parseFormat(yaml['format'] as String?) ??
        OutputFormat.json;
    var outputDir = (results['output'] as String?) ??
        yaml['output_dir'] as String? ??
        _defaultOutputDir(format);
    String? sourceLocale = (results['source'] as String?) ??
        (yaml.containsKey('source_locale')
            ? yaml['source_locale']?.toString()
            : null);

    if (locales == null || locales.isEmpty) {
      if (!interactive) {
        logger.error(
          'No locales given. Pass --locale en --locale ar, or run '
          '`l10n_extractor init` to create ${ExtractorConfig.configFileName}.',
        );
        return 64;
      }
      logger.info(logger.bold('l10n_extractor $version'));
      logger.info(logger.dim('Scanning: $projectRoot'));
      logger.blank();
      locales = Prompts.askLocales();
      format = Prompts.askFormat(format);
      outputDir = Prompts.askOutputDir(_defaultOutputDir(format));
      sourceLocale = Prompts.askSourceLocale(locales);
    }

    if (locales.isEmpty) {
      logger.error('At least one locale is required.');
      return 64;
    }
    if (sourceLocale != null && sourceLocale.isEmpty) sourceLocale = null;
    if (sourceLocale != null && !locales.contains(sourceLocale)) {
      logger.error('Source locale "$sourceLocale" is not part of $locales.');
      return 64;
    }

    final config = ExtractorConfig(
      projectRoot: projectRoot,
      include: _stringList(results['include']) ??
          _yamlList(yaml['include']) ??
          const ['lib'],
      exclude: [
        ...ExtractorConfig.defaultExclude,
        ..._yamlList(yaml['exclude']) ?? const [],
        ..._stringList(results['exclude']) ?? const [],
      ],
      locales: locales,
      sourceLocale: sourceLocale,
      outputDir: outputDir,
      format: format,
      keyStyle: _parseKeyStyle(results['key-style'] as String?) ??
          _parseKeyStyle(yaml['key_style'] as String?) ??
          KeyStyle.snake,
      groupByFile: (results['group-by-file'] as bool?) ??
          yaml['group_by_file'] as bool? ??
          false,
      includeInterpolations: (results['interpolations'] as bool?) ??
          yaml['include_interpolations'] as bool? ??
          true,
      keysClassPath:
          (results['keys-class'] as String?) ?? yaml['keys_class'] as String?,
      prune: results['prune'] as bool,
      dryRun: results['dry-run'] as bool,
      minLength: _asInt(yaml['min_length']) ?? 2,
      maxKeyWords: _asInt(yaml['max_key_words']) ?? 6,
      ignoreMapKeys: yaml['ignore_map_keys'] as bool? ?? true,
      ignoreFunctions: {
        ...ExtractorConfig.defaultIgnoreFunctions,
        ..._yamlList(yaml['ignore_functions']) ?? const [],
      },
      ignoreNamedArguments: {
        ...ExtractorConfig.defaultIgnoreNamedArguments,
        ..._yamlList(yaml['ignore_named_arguments']) ?? const [],
      },
      ignorePatterns: _yamlList(yaml['ignore_patterns']) ?? const [],
      reportPath: results['report'] as String?,
    );

    if (interactive && !config.dryRun) {
      logger.blank();
      logger.info(
          'About to write ${logger.bold('${config.locales.length}')} locale file(s) '
          'into ${logger.cyan(config.outputDir)}:');
      final writer = TranslationWriter(config);
      for (final locale in config.locales) {
        final relative = p.relative(writer.fileFor(locale), from: projectRoot);
        final marker = locale == config.sourceLocale
            ? ' (source, keeps original text)'
            : '';
        logger.info('  • $relative$marker');
      }
      logger.blank();
      if (!Prompts.confirm('Continue?')) {
        logger.warn('Aborted.');
        return 0;
      }
    }

    final stopwatch = Stopwatch()..start();
    final result = Extractor(config).run();
    stopwatch.stop();

    _printSummary(config, result, stopwatch.elapsed);
    return 0;
  }

  int _init(ArgResults results) {
    final projectRoot = p.normalize(p.absolute(results['path'] as String));
    final interactive = !(results['yes'] as bool) && Prompts.isInteractive;
    final file = File(p.join(projectRoot, ExtractorConfig.configFileName));
    if (file.existsSync() && interactive) {
      final overwrite = Prompts.confirm(
        '${ExtractorConfig.configFileName} already exists. Overwrite?',
        defaultValue: false,
      );
      if (!overwrite) {
        logger.warn('Kept the existing file.');
        return 0;
      }
    }

    // Flags win; anything left over is asked for interactively.
    var locales = _stringList(results['locale']);
    var format = _parseFormat(results['format'] as String?);
    var outputDir = results['output'] as String?;
    if (interactive) {
      locales ??= Prompts.askLocales();
      format ??= Prompts.askFormat(OutputFormat.json);
      outputDir ??= Prompts.askOutputDir(_defaultOutputDir(format));
    }
    locales ??= const ['en'];
    format ??= OutputFormat.json;
    outputDir ??= _defaultOutputDir(format);

    file.writeAsStringSync(
        ExtractorConfig.sampleYaml(locales, outputDir, format));
    logger.success('Created ${p.relative(file.path, from: projectRoot)}');
    logger.info(logger.dim('Now run: dart run l10n_extractor extract'));
    return 0;
  }

  // ---------------------------------------------------------------- output

  void _printSummary(
      ExtractorConfig config, ExtractionResult result, Duration elapsed) {
    logger.blank();
    logger.info(logger.bold('Scan'));
    logger.info('  Files scanned      ${result.scannedFiles}');
    logger.info('  Strings found      ${result.totalOccurrences}');
    logger.info('  Unique keys        ${result.keyed.length}');
    logger.info('  Skipped literals   ${result.skippedStrings}');
    if (result.unparsableFiles.isNotEmpty) {
      logger.warn(
          '${result.unparsableFiles.length} file(s) could not be parsed:');
      for (final file in result.unparsableFiles.take(5)) {
        logger.info('  ${logger.dim(file)}');
      }
    }

    logger.blank();
    logger.info(logger.bold(
        config.dryRun ? 'Locales (dry run, nothing written)' : 'Locales'));
    for (final locale in result.locales) {
      final relative = p.relative(locale.path, from: config.projectRoot);
      final parts = <String>[
        '+${locale.added} new',
        '${locale.existing} kept',
        if (locale.pruned > 0) '-${locale.pruned} pruned',
        if (locale.created) 'created',
      ];
      logger.info(
          '  ${locale.locale.padRight(6)} $relative  ${logger.dim(parts.join(', '))}');
    }

    final keysClass = config.keysClassPath;
    if (keysClass != null && keysClass.isNotEmpty && !config.dryRun) {
      logger.info('  ${logger.dim('keys class -> $keysClass')}');
    }
    final report = config.reportPath;
    if (report != null && report.isNotEmpty) {
      logger.info('  ${logger.dim('report      -> $report')}');
    }

    logger.blank();
    if (config.dryRun) {
      logger.success('Dry run finished in ${elapsed.inMilliseconds}ms.');
    } else {
      logger.success('Done in ${elapsed.inMilliseconds}ms.');
      if (config.sourceLocale == null) {
        logger.info(logger.dim(
            'All values were written as "" — fill them in with your translations.'));
      } else {
        logger.info(logger.dim(
            'Values for locales other than "${config.sourceLocale}" were written as "".'));
      }
    }
  }

  void _printUsage(ArgParser parser) {
    logger.blank();
    logger.info(logger.bold('l10n_extractor $version'));
    logger.info(
        'Extract hardcoded strings from a Flutter/Dart project into translation files.');
    logger.blank();
    logger.info(logger.bold('Usage'));
    logger.info('  dart run l10n_extractor <command> [path] [options]');
    logger.blank();
    logger.info(logger.bold('Commands'));
    logger.info(
        '  extract   Scan the project and write/merge the locale files (default).');
    logger.info(
        '  init      Create ${ExtractorConfig.configFileName} interactively.');
    logger.info('  help      Show this help.');
    logger.blank();
    logger.info(logger.bold('Options'));
    logger.info(parser.usage);
    logger.blank();
    logger.info(logger.bold('Examples'));
    logger.info('  dart run l10n_extractor extract');
    logger.info(
        '  dart run l10n_extractor extract -l en -l ar -l fr --source en');
    logger.info(
        '  dart run l10n_extractor extract --format arb --output lib/l10n');
    logger.info(
        '  dart run l10n_extractor extract --dry-run --report l10n_report.json');
    logger.blank();
  }

  // ----------------------------------------------------------------- utils

  ArgParser _buildParser() {
    return ArgParser()
      ..addMultiOption('locale',
          abbr: 'l',
          splitCommas: true,
          help: 'Locale codes to generate, e.g. -l en -l ar or -l en,ar.')
      ..addOption('source',
          abbr: 's',
          help:
              'Locale that keeps the original text. Others are written as "".')
      ..addOption('format',
          abbr: 'f', allowed: ['json', 'arb'], help: 'Output file format.')
      ..addOption('output',
          abbr: 'o', help: 'Directory for the generated locale files.')
      ..addOption('path',
          defaultsTo: '.',
          help: 'Project root to scan (can also be given positionally).')
      ..addMultiOption('include',
          help: 'Folders or files to scan. Defaults to lib.')
      ..addMultiOption('exclude', help: 'Extra path fragments to skip.')
      ..addOption('key-style',
          allowed: ['snake', 'camel'], help: 'Casing of generated keys.')
      // defaultsTo: null so an absent flag falls through to the config file
      // instead of overriding it with `false`.
      ..addFlag('group-by-file',
          defaultsTo: null,
          help: 'Nest keys under their file, e.g. login_page.sign_in.')
      ..addFlag('interpolations',
          defaultsTo: null,
          help: "Extract 'Hello \$name' as \"Hello {name}\". On by default.")
      ..addOption('keys-class',
          help: 'Path of a generated Dart class of key constants.')
      ..addFlag('prune',
          negatable: false,
          help: 'Remove keys that no longer exist in the code.')
      ..addFlag('dry-run',
          abbr: 'n', negatable: false, help: 'Show what would change only.')
      ..addOption('report',
          help: 'Write a JSON report of every key and where it was found.')
      ..addFlag('yes',
          abbr: 'y', negatable: false, help: 'Skip all interactive prompts.')
      ..addFlag('interactive',
          negatable: false,
          help:
              'Ask the questions even when stdin is not a terminal (piped answers).')
      ..addFlag('help', abbr: 'h', negatable: false, help: 'Show usage.')
      ..addFlag('version', negatable: false, help: 'Show the version.');
  }

  String _defaultOutputDir(OutputFormat format) =>
      format == OutputFormat.arb ? 'lib/l10n' : 'assets/translations';

  OutputFormat? _parseFormat(String? value) =>
      value == null || value.isEmpty ? null : OutputFormat.parse(value);

  KeyStyle? _parseKeyStyle(String? value) =>
      value == null || value.isEmpty ? null : KeyStyle.parse(value);

  List<String>? _stringList(Object? value) {
    if (value is List && value.isNotEmpty) {
      return value.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
    }
    return null;
  }

  List<String>? _yamlList(Object? value) {
    if (value is List) {
      return value.map((e) => '$e'.trim()).where((e) => e.isNotEmpty).toList();
    }
    if (value is String && value.trim().isNotEmpty) {
      return value
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return null;
  }

  int? _asInt(Object? value) =>
      value is int ? value : int.tryParse('${value ?? ''}');
}
