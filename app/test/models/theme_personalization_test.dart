import 'package:flutter_test/flutter_test.dart';

import 'theme_personalization_cases.dart';

void main() {
  for (final item in personalizationCases.entries) {
    test(item.key, item.value);
  }
}
