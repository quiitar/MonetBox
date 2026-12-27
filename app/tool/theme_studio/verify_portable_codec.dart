import 'dart:io';
import '../../test/services/theme_studio/portable_codec_cases.dart';

Future<void> main() async {
  var failures = 0;
  for (final (name, run) in portableCodecCases) {
    try {
      await run();
      stdout.writeln('PASS $name');
    } catch (error, stack) {
      failures++;
      stderr.writeln('FAIL $name: $error\n$stack');
    }
  }
  stdout.writeln(
    '${portableCodecCases.length - failures}/${portableCodecCases.length} passed',
  );
  if (failures != 0) exitCode = 1;
}
