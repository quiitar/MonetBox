import 'package:flutter_test/flutter_test.dart';

import 'theme_feedback_cases.dart';

void main() {
  for (final item in feedbackCases.entries) {
    test(item.key, item.value);
  }
}
