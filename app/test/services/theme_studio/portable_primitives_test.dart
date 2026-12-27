import 'package:flutter_test/flutter_test.dart';
import 'portable_primitives_cases.dart';

void main() {
  for (final (name, run) in portablePrimitivesCases) {
    test(name, run);
  }
}
