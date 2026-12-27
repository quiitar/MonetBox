import 'dart:io';
import '../../test/services/theme_studio/theme_photo_png_cases.dart';

void main() {
  var failures = 0;
  for (final (name, run) in themePhotoPngCases) {
    try {
      run();
      stdout.writeln('PASS $name');
    } catch (error, stack) {
      failures++;
      stderr.writeln('FAIL $name: $error\n$stack');
    }
  }
  stdout.writeln(
    '${themePhotoPngCases.length - failures}/${themePhotoPngCases.length} passed',
  );
  if (failures != 0) exitCode = 1;
}
