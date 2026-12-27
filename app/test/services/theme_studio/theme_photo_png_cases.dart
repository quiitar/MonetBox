import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:lxbox/services/theme_studio/canonical_png.dart';
import 'package:lxbox/services/theme_studio/theme_photo_png.dart';

import 'theme_photo_header_cases.dart' show checkPhoto;

Uint8List inspectRgb(Uint8List png) {
  final b = ByteData.sublistView(png);
  final idat = BytesBuilder();
  var pos = 8;
  while (pos < png.length) {
    final length = b.getUint32(pos);
    if (b.getUint32(pos + 4) == 0x49444154) {
      idat.add(Uint8List.sublistView(png, pos + 8, pos + 8 + length));
    }
    pos += 12 + length;
  }
  final rows = ZLibDecoder().convert(idat.takeBytes());
  final channels = png[25] == 6 ? 4 : 3;
  // Reverse all standard filters so tests do not depend on encoder choices.
  final width = b.getUint32(16);
  final height = b.getUint32(20);
  final stride = width * channels;
  final result = Uint8List(stride * height);
  for (var y = 0; y < height; y++) {
    final rowStart = y * (stride + 1);
    final filter = rows[rowStart];
    for (var i = 0; i < stride; i++) {
      final left = i < channels ? 0 : result[y * stride + i - channels];
      final up = y == 0 ? 0 : result[(y - 1) * stride + i];
      final corner = y == 0 || i < channels
          ? 0
          : result[(y - 1) * stride + i - channels];
      final p = left + up - corner;
      final pa = (p - left).abs(), pb = (p - up).abs(), pc = (p - corner).abs();
      final prediction = switch (filter) {
        0 => 0,
        1 => left,
        2 => up,
        3 => (left + up) ~/ 2,
        _ =>
          pa <= pb && pa <= pc
              ? left
              : pb <= pc
              ? up
              : corner,
      };
      result[y * stride + i] = (rows[rowStart + 1 + i] + prediction) & 255;
    }
  }
  return result;
}

final themePhotoPngCases = <(String, void Function())>[
  (
    'all eight EXIF poses map the actual pixel grid once',
    () {
      final pixels = Uint8List.fromList([
        for (var i = 1; i <= 6; i++) ...[i * 20, 0, 0, 255],
      ]);
      const poses = [
        [1, 2, 3, 4, 5, 6],
        [3, 2, 1, 6, 5, 4],
        [6, 5, 4, 3, 2, 1],
        [4, 5, 6, 1, 2, 3],
        [1, 4, 2, 5, 3, 6],
        [4, 1, 5, 2, 6, 3],
        [6, 3, 5, 2, 4, 1],
        [3, 6, 2, 5, 1, 4],
      ];
      for (var pose = 1; pose <= 8; pose++) {
        final bytes = ThemePhotoPng.encodeFit(pixels, 3, 2, pose);
        final dim = CanonicalPng.validate(bytes);
        final rgb = inspectRgb(bytes);
        checkPhoto(bytes[25] == 2, 'opaque data must encode RGB');
        checkPhoto(
          dim.width == (pose <= 4 ? 3 : 2) && dim.height == (pose <= 4 ? 2 : 3),
          'orientation dimension mismatch',
        );
        for (var p = 0; p < 6; p++) {
          checkPhoto(
            rgb[p * 3] == poses[pose - 1][p] * 20,
            'wrong orientation $pose at pixel $p',
          );
        }
      }
    },
  ),
  (
    'alpha stays intact in the strict RGBA format',
    () {
      final pixels = Uint8List.fromList([20, 100, 30, 0, 115, 77, 34, 96]);
      final bytes = ThemePhotoPng.encodeFit(pixels, 2, 1, 1);
      CanonicalPng.validate(bytes);
      checkPhoto(
        bytes[25] == 6 && inspectRgb(bytes).join(',') == pixels.join(','),
        'alpha lost',
      );
    },
  ),
  (
    'noisy raster is adaptively fit below 512 KiB without stretching',
    () {
      final random = Random(23);
      final pixels = Uint8List.fromList(
        List.generate(
          900 * 450 * 4,
          (i) => i % 4 == 3 ? 255 : random.nextInt(256),
        ),
      );
      final bytes = ThemePhotoPng.encodeFit(pixels, 900, 450, 1);
      final size = CanonicalPng.validate(bytes);
      checkPhoto(
        bytes.length <= 524288 &&
            size.width < 900 &&
            size.width > 180 &&
            (size.width / size.height - 2).abs() < 0.02,
        'raster did not fit with a stable aspect ratio',
      );
    },
  ),
];
