import 'dart:io';
import '../../test/services/theme_studio/theme_feedback_json_cases.dart';

void main() {
  var failures = 0;
  for (final (name, run) in themeFeedbackJsonCases) {
    try {
      run();
      stdout.writeln('PASS $name');
    } catch (error, stack) {
      failures++;
      stderr.writeln('FAIL $name: $error\n$stack');
    }
  }
  stdout.writeln(
    '${themeFeedbackJsonCases.length - failures}/${themeFeedbackJsonCases.length} passed',
  );
  if (failures != 0) exitCode = 1;
}
