import 'dart:io';
import '../../test/services/theme_studio/portable_primitives_cases.dart';

void main() {
  var failures = 0;
  for (final (name, run) in portablePrimitivesCases) {
    try {
      run();
      stdout.writeln('PASS $name');
    } catch (error, stack) {
      failures++;
      stderr.writeln('FAIL $name: $error\n$stack');
    }
  }
  stdout.writeln(
    '${portablePrimitivesCases.length - failures}/${portablePrimitivesCases.length} passed',
  );
  if (failures != 0) exitCode = 1;
}
