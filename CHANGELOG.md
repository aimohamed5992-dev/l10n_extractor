## 0.1.4

- Fix `group_by_file` in `l10n_extractor.yaml` being ignored. The CLI flag
  defaulted to `false` rather than "unset", so it always overrode the config
  file. Found while running the tool against a real project.

## 0.1.3

- Fix `--version` and the help header reporting a stale release number. The
  constant is now guarded by a test that compares it with `pubspec.yaml`, so it
  cannot drift again.

## 0.1.2

- `--report` now works together with `--dry-run`. The report describes what a
  run *would* do, so writing it was the one thing a dry run should still do —
  previously it was skipped, which left no way to inspect the result without
  writing locale files into the project.

## 0.1.1

- Widen the `analyzer` constraint to `>=7.0.0 <15.0.0`. The scanner no longer
  touches AST members that were renamed between analyzer majors
  (`NamedType.name2` -> `name`, `NamedExpression` -> `NamedArgument`), so the
  package now resolves on new and old SDKs alike. Verified against analyzer
  7.7.1, 8.1.1 and 14.1.0.

## 0.1.0

- First release.
- `extract` command: AST-based scan of every Dart file, key generation, and one
  translation file per locale with untranslated values written as `""`.
- Interactive prompts for locales, format, output folder and source locale, plus a
  fully scripted mode via flags or `l10n_extractor.yaml`.
- JSON and ARB output, `--group-by-file` nesting, snake/camel key styles.
- Safe re-runs: existing translations are kept, only new keys are appended.
- Optional generated `LocaleKeys` class, JSON report, `--dry-run` and `--prune`.
- Heuristics validated against real projects: index keys, equality comparisons,
  placeholder-only strings and interpolated URL templates are skipped.
- `--interactive` to answer the prompts from a pipe; Ctrl-D cancels a run instead of
  falling back to the defaults.
