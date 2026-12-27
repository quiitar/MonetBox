import 'dart:io';
import '../../test/services/theme_studio/theme_file_boundary_cases.dart';

Future<void> main() async {
  var failures = 0;
  for (final (name, run) in themeFileBoundaryCases) {
    try {
      await run();
      stdout.writeln('PASS $name');
    } catch (error, stack) {
      failures++;
      stderr.writeln('FAIL $name: $error\n$stack');
    }
  }
  stdout.writeln(
    '${themeFileBoundaryCases.length - failures}/${themeFileBoundaryCases.length} passed',
  );
  if (failures != 0) exitCode = 1;
}
