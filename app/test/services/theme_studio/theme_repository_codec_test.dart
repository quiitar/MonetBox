import 'package:flutter_test/flutter_test.dart';

import 'theme_repository_codec_cases.dart';

void main() {
  for (final fixture in repositoryCodecFixtures) {
    test(
      'strict codec + persisted roundtrip: $fixture',
      () => checkRepositoryPortableRoundTrip(fixture),
    );
  }
}
