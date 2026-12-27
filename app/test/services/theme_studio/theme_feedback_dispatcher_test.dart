import 'package:flutter_test/flutter_test.dart';

import 'theme_feedback_dispatcher_cases.dart';

void main() {
  for (final item in feedbackDispatcherCases.entries) {
    test(item.key, item.value);
  }
}
