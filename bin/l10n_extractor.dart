import 'dart:io';

import 'package:l10n_extractor/l10n_extractor.dart';

Future<void> main(List<String> arguments) async {
  exitCode = await CliRunner().run(arguments);
}
