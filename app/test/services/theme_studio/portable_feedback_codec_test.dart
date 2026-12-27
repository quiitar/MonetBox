import 'package:flutter_test/flutter_test.dart';
import 'portable_feedback_codec_cases.dart';

void main() {
  for (final (name, run) in portableFeedbackCodecCases) {
    test(name, run);
  }
}
