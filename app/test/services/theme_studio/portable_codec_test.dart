import 'package:flutter_test/flutter_test.dart';
import 'portable_codec_cases.dart';

void main() {
  for (final (name, run) in portableCodecCases) {
    test(name, run);
  }
}
