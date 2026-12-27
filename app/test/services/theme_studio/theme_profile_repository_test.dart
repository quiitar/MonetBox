import 'package:flutter_test/flutter_test.dart';

import 'theme_profile_repository_cases.dart';

void main() {
  for (final item in repositoryCases.entries) {
    test(item.key, item.value);
  }
}
