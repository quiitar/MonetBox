import 'dart:io';
import '../../test/services/theme_studio/portable_feedback_codec_cases.dart';

Future<void> main() async {
  var failures = 0;
  for (final (name, run) in portableFeedbackCodecCases) {
    try {
      await run();
      stdout.writeln('PASS $name');
    } catch (error, stack) {
      failures++;
      stderr.writeln('FAIL $name: $error\n$stack');
    }
  }
  stdout.writeln(
    '${portableFeedbackCodecCases.length - failures}/${portableFeedbackCodecCases.length} passed',
  );
  if (failures != 0) exitCode = 1;
}
