import 'package:flutter_test/flutter_test.dart';
import 'theme_file_boundary_cases.dart';

void main() {
  for (final (name, run) in themeFileBoundaryCases) {
    test(name, run);
  }
}
