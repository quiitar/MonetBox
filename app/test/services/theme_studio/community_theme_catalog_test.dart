import 'package:flutter_test/flutter_test.dart';

import 'community_theme_catalog_cases.dart' as cases;

void main() {
  test(
    'strict pinned community catalog, real fixture and rejection matrix',
    cases.main,
  );
}
