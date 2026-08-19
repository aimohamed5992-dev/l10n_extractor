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
