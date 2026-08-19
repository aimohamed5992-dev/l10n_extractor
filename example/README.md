# example_app

A deliberately un-localized sample project used to try the extractor out. It contains the
usual mix a real app has: asset paths, route names, map literals, string interpolation,
a `fontFamily`, and some text that is already in Arabic.

```bash
# from the package root
dart run l10n_extractor extract example -y
```

`l10n_extractor.yaml` here holds the settings, so the command needs no flags. The
generated files land in `assets/translations/` and `lib/generated/locale_keys.g.dart`.
