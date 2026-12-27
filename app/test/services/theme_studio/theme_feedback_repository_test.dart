import 'package:flutter_test/flutter_test.dart';
import 'theme_feedback_repository_cases.dart';

void main() => test(
  'v3 canonical clips deduplicate and historical pins verify',
  checkFeedbackRepository,
);
