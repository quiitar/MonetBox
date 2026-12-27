import 'package:flutter_test/flutter_test.dart';
import 'theme_wav_cases.dart';

void main() {
  for (final (name, run) in themeWavCases) {
    test(name, run);
  }
}
