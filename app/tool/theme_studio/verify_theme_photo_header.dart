import 'dart:io';
import '../../test/services/theme_studio/theme_photo_header_cases.dart';

void main() {
  var failures = 0;
  for (final (name, run) in themePhotoHeaderCases) {
    try {
      run();
      stdout.writeln('PASS $name');
    } catch (error, stack) {
      failures++;
      stderr.writeln('FAIL $name: $error\n$stack');
    }
  }
  stdout.writeln(
    '${themePhotoHeaderCases.length - failures}/${themePhotoHeaderCases.length} passed',
  );
  if (failures != 0) exitCode = 1;
}
