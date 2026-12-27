import 'package:flutter_test/flutter_test.dart';
import 'theme_feedback_json_cases.dart';

void main() {
  for (final (name, run) in themeFeedbackJsonCases) {
    test(name, run);
  }
}
