import 'package:flutter_test/flutter_test.dart';

import 'theme_profile_cases.dart';

void main() {
  for (final item in modelCases.entries) {
    test(item.key, item.value);
  }
}
