import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_local_image_codec.dart';
import 'package:lxbox/services/theme_studio/theme_photo_png.dart';

import 'theme_photo_header_cases.dart';
import 'theme_photo_png_cases.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final (name, run) in [...themePhotoHeaderCases, ...themePhotoPngCases]) {
    test(name, run);
  }
  for (final file in [
    'orientation.jpg',
    'alpha.webp',
    'alpha-lossy.webp',
    'palette.png',
  ]) {
    test(
      'actual decoder yields shareable, metadata-free pixels for $file',
      () async {
        final result = await ThemeLocalImageCodec.normalizeBackground(
          photoFixture(file),
        );
        expect(result.mimeType, 'image/png');
        expect(result.bytes, lessThanOrEqualTo(524288));
        final rotated = file != 'palette.png';
        expect((result.width, result.height), rotated ? (12, 18) : (18, 12));
        final png = await PortableThemeCodec.verifiedBackgroundBytes(result);
        expect(
          latin1.decode(png),
          isNot(contains('theme photo private metadata sentinel')),
        );
        expect(await PortableThemeCodec.decodeBackground(png), result);
        final channels = png[25] == 6 ? 4 : 3;
        final rgb = inspectRgb(png);
        if (rotated) {
          int component(int x, int y, int c) =>
              rgb[(y * result.width + x) * channels + c];
          expect(component(6, 2, 0), greaterThan(component(6, 2, 2)));
          expect(component(6, 15, 2), greaterThan(component(6, 15, 0)));
        }
        if (file != 'orientation.jpg') {
          expect(channels, 4);
          expect([for (var i = 3; i < rgb.length; i += 4) rgb[i]], contains(0));
        }
      },
    );
  }
  test(
    'selected canonical PNG retains byte-identical verified pixels',
    () async {
      final rgba = Uint8List.fromList([230, 20, 20, 255, 0, 65, 140, 180]);
      final source = ThemePhotoPng.encodeFit(rgba, 2, 1, 1);
      final original = await PortableThemeCodec.decodeBackground(source);
      expect(await ThemeLocalImageCodec.normalizeBackground(source), original);
    },
  );
  test('animated selection fails without exposing input content', () async {
    for (final file in ['animated.png', 'animated.webp']) {
      await expectLater(
        ThemeLocalImageCodec.normalizeBackground(photoFixture(file)),
        throwsA(
          isA<ThemeLocalImageException>().having(
            (e) => e.code,
            'code',
            ThemeLocalImageCode.animated,
          ),
        ),
      );
    }
  });
}
