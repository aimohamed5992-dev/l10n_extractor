import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/source/line_info.dart';

import 'extracted_string.dart';
import 'string_filters.dart';

/// Result of scanning a single file.
class FileScanResult {
  FileScanResult(
      {required this.strings,
      required this.skipped,
      required this.parseFailed});

  final List<ExtractedString> strings;
  final int skipped;
  final bool parseFailed;
}

/// Parses Dart source into an AST and collects every string literal that looks
/// like user-facing copy.
class DartStringScanner {
  DartStringScanner({
    required this.filters,
    required this.ignoreFunctions,
    required this.ignoreNamedArguments,
    this.ignoreMapKeys = true,
    this.includeInterpolations = true,
  });

  final StringFilters filters;
  final Set<String> ignoreFunctions;
  final Set<String> ignoreNamedArguments;
  final bool ignoreMapKeys;
  final bool includeInterpolations;

  FileScanResult scan({required String source, required String relativePath}) {
    final ParseStringResult result;
    try {
      result = parseString(
          content: source, path: relativePath, throwIfDiagnostics: false);
    } on Exception {
      return FileScanResult(strings: const [], skipped: 0, parseFailed: true);
    }

    final visitor = _StringVisitor(
      scanner: this,
      lineInfo: result.lineInfo,
      relativePath: relativePath,
    );
    result.unit.accept(visitor);
    return FileScanResult(
      strings: visitor.found,
      skipped: visitor.skipped,
      parseFailed: false,
    );
  }
}

class _StringVisitor extends RecursiveAstVisitor<void> {
  _StringVisitor({
    required this.scanner,
    required this.lineInfo,
    required this.relativePath,
  });

  final DartStringScanner scanner;
  final LineInfo lineInfo;
  final String relativePath;

  final List<ExtractedString> found = [];
  int skipped = 0;

  // Strings inside directives and annotations are never user-facing.
  @override
  void visitImportDirective(ImportDirective node) {}
  @override
  void visitExportDirective(ExportDirective node) {}
  @override
  void visitPartDirective(PartDirective node) {}
  @override
  void visitPartOfDirective(PartOfDirective node) {}
  @override
  void visitAnnotation(Annotation node) {}

  // `assert(cond, 'developer message')` is never shown to a user.
  @override
  void visitAssertStatement(AssertStatement node) {}
  @override
  void visitAssertInitializer(AssertInitializer node) {}

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    _record(node, node.value, const []);
  }

  @override
  void visitAdjacentStrings(AdjacentStrings node) {
    // 'foo' 'bar' is a single logical string; handle it as one and do not
    // descend into the individual parts.
    final buffer = StringBuffer();
    final placeholders = <String>[];
    for (final part in node.strings) {
      if (part is SimpleStringLiteral) {
        buffer.write(part.value);
      } else if (part is StringInterpolation) {
        final flattened = _flatten(part, placeholders);
        if (flattened == null) {
          skipped++;
          return;
        }
        buffer.write(flattened);
      } else {
        skipped++;
        return;
      }
    }
    _record(node, buffer.toString(), placeholders);
  }

  @override
  void visitStringInterpolation(StringInterpolation node) {
    if (!scanner.includeInterpolations) {
      skipped++;
      return;
    }
    final placeholders = <String>[];
    final flattened = _flatten(node, placeholders);
    if (flattened == null) {
      skipped++;
      return;
    }
    _record(node, flattened, placeholders);
  }

  /// Rewrites `'Hi $name'` into `Hi {name}`, appending the placeholder names to
  /// [placeholders]. Returns `null` when the interpolation cannot be represented.
  String? _flatten(StringInterpolation node, List<String> placeholders) {
    final buffer = StringBuffer();
    for (final element in node.elements) {
      if (element is InterpolationString) {
        buffer.write(element.value);
      } else if (element is InterpolationExpression) {
        final name = _placeholderName(element.expression, placeholders);
        placeholders.add(name);
        buffer.write('{$name}');
      }
    }
    return buffer.toString();
  }

  String _placeholderName(Expression expression, List<String> existing) {
    String? base;
    if (expression is SimpleIdentifier) {
      base = expression.name;
    } else if (expression is PrefixedIdentifier) {
      base = expression.identifier.name;
    } else if (expression is PropertyAccess) {
      base = expression.propertyName.name;
    } else if (expression is MethodInvocation) {
      base = expression.methodName.name;
    }
    var name = _sanitizeIdentifier(base ?? '');
    if (name.isEmpty) name = 'arg';
    if (!existing.contains(name)) return name;
    var index = 2;
    while (existing.contains('$name$index')) {
      index++;
    }
    return '$name$index';
  }

  String _sanitizeIdentifier(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '');
    if (cleaned.isEmpty || RegExp(r'^[0-9]').hasMatch(cleaned)) return '';
    return cleaned;
  }

  void _record(StringLiteral node, String value, List<String> placeholders) {
    if (_shouldSkip(node)) {
      skipped++;
      return;
    }
    if (!scanner.filters.isTranslatable(value)) {
      skipped++;
      return;
    }
    final location = lineInfo.getLocation(node.offset);
    found.add(
      ExtractedString(
        value: value.trim(),
        file: relativePath,
        line: location.lineNumber,
        column: location.columnNumber,
        placeholders: List.of(placeholders),
      ),
    );
  }

  bool _shouldSkip(StringLiteral node) {
    final parent = node.parent;
    if (parent == null) return false;

    // Already localized: 'key'.tr(), 'key'.tr, tr('key')
    if (parent is MethodInvocation && identical(parent.target, node)) {
      return true;
    }
    if (parent is PropertyAccess && identical(parent.target, node)) return true;

    // `status == 'pending'` is a comparison against a state value, not copy.
    if (parent is BinaryExpression &&
        (parent.operator.lexeme == '==' || parent.operator.lexeme == '!=')) {
      return true;
    }

    // Index keys are json/api field names: data['name'], prefs['token'].
    if (parent is IndexExpression && identical(parent.index, node)) return true;

    // Map keys are usually json/api field names.
    if (scanner.ignoreMapKeys &&
        parent is MapLiteralEntry &&
        identical(parent.key, node)) {
      return true;
    }

    // Named arguments such as `key:` or `fontFamily:`. The AST class for them
    // was renamed (NamedExpression -> NamedArgument) between analyzer major
    // versions, so the label is read from the source text instead of the type.
    final label = _namedArgumentLabel(parent);
    if (label != null && scanner.ignoreNamedArguments.contains(label)) {
      return true;
    }

    // Arguments of a call that never takes user-facing text.
    final argumentList = label != null ? parent.parent : parent;
    if (argumentList is ArgumentList) {
      final callName = _callName(argumentList.parent);
      if (callName != null && scanner.ignoreFunctions.contains(callName)) {
        return true;
      }
    }

    // `case 'value':` is control flow, not copy. The literal sits inside a
    // ConstantPattern on modern Dart and directly under SwitchCase on legacy
    // switch statements.
    if (parent is ConstantPattern || parent is SwitchCase) return true;

    return false;
  }

  /// Returns `foo` when [node] wraps a `foo: value` argument, else `null`.
  String? _namedArgumentLabel(AstNode node) {
    if (node is ArgumentList || node.parent is! ArgumentList) return null;
    return _label.firstMatch(node.toSource())?.group(1);
  }

  static final _label = RegExp(r'^([a-zA-Z_$][a-zA-Z0-9_$]*)\s*:');

  String? _callName(AstNode? node) {
    if (node is MethodInvocation) return node.methodName.name;
    if (node is InstanceCreationExpression) {
      // NamedType.name2 became `name` in analyzer 8; reading the source text
      // keeps this working across every supported analyzer version.
      final source = node.constructorName.type.toSource();
      final generics = source.indexOf('<');
      final name = generics == -1 ? source : source.substring(0, generics);
      return name.split('.').last;
    }
    if (node is Annotation) return node.name.name;
    return null;
  }
}
