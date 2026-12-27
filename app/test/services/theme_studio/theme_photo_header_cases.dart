import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:lxbox/services/theme_studio/theme_photo_header.dart';
import 'package:lxbox/services/theme_studio/theme_png_bits.dart';

Uint8List photoFixture(String name) =>
    File('test/fixtures/theme_studio/local_images/$name').readAsBytesSync();

void checkPhoto(bool condition, String reason) {
  if (!condition) throw StateError(reason);
}

void rejectsPhoto(Uint8List bytes, ThemeLocalImageCode code) {
  try {
    ThemePhotoHeader.inspect(bytes);
    throw StateError('Expected $code');
  } on ThemeLocalImageException catch (error) {
    checkPhoto(error.code == code, 'Expected $code but got ${error.code}');
  }
}

const _sentinel = 'theme photo private metadata sentinel';

final themePhotoHeaderCases = <(String, void Function())>[
  (
    'accepts progressive JPEG and strips EXIF after reading orientation',
    () {
      final raw = photoFixture('orientation.jpg');
      final p = ThemePhotoHeader.inspect(raw);
      checkPhoto(
        p.format == ThemePhotoFormat.jpeg && p.width == 18 && p.height == 12,
        'JPEG dimensions',
      );
      checkPhoto(p.orientation == 6, 'EXIF orientation lost');
      checkPhoto(
        latin1.decode(raw).contains(_sentinel) &&
            !latin1.decode(p.bytes).contains(_sentinel),
        'EXIF not stripped',
      );
    },
  ),
  (
    'accepts both static alpha WebP types but strips their EXIF',
    () {
      for (final name in ['alpha.webp', 'alpha-lossy.webp']) {
        final raw = photoFixture(name);
        final p = ThemePhotoHeader.inspect(raw);
        checkPhoto(
          p.format == ThemePhotoFormat.webp && p.width == 18 && p.height == 12,
          'WebP dimensions',
        );
        checkPhoto(p.orientation == 6, 'WebP EXIF orientation lost');
        checkPhoto(
          !latin1.decode(p.bytes).contains(_sentinel),
          'WebP EXIF not stripped',
        );
        final normalized = ThemePhotoHeader.inspect(p.bytes);
        checkPhoto(
          normalized.orientation == 1,
          'metadata survived RIFF normalization',
        );
      }
    },
  ),
  (
    'accepts indexed PNG with transparency while discarding its metadata',
    () {
      final p = ThemePhotoHeader.inspect(photoFixture('palette.png'));
      checkPhoto(
        p.format == ThemePhotoFormat.png && p.width == 18 && p.height == 12,
        'PNG dimensions',
      );
      final encoded = latin1.decode(p.bytes);
      checkPhoto(
        !encoded.contains(_sentinel) &&
            encoded.contains('PLTE') &&
            encoded.contains('tRNS'),
        'PNG pixel semantics changed',
      );
    },
  ),
  (
    'rejects animated PNG and WebP before a frame is decoded',
    () {
      rejectsPhoto(photoFixture('animated.png'), ThemeLocalImageCode.animated);
      rejectsPhoto(photoFixture('animated.webp'), ThemeLocalImageCode.animated);
      final falseFlag = photoFixture('animated.webp')..[20] &= ~2;
      rejectsPhoto(falseFlag, ThemeLocalImageCode.animated);
    },
  ),
  (
    'rejects unsupported, empty and oversized encoded bytes',
    () {
      rejectsPhoto(
        Uint8List.fromList(ascii.encode('GIF89a')),
        ThemeLocalImageCode.unsupported,
      );
      rejectsPhoto(Uint8List(0), ThemeLocalImageCode.invalid);
      rejectsPhoto(
        Uint8List(ThemePhotoHeader.maxSourceBytes + 1),
        ThemeLocalImageCode.tooLarge,
      );
    },
  ),
  (
    'rejects oversized dimensions in a genuine JPEG header before decode',
    () {
      final raw = photoFixture('orientation.jpg');
      var sof = 2;
      while (raw[sof + 1] != 0xc2) {
        sof += 2 + ((raw[sof + 2] << 8) | raw[sof + 3]);
      }
      raw[sof + 5] = 0xff;
      raw[sof + 6] = 0xff;
      rejectsPhoto(raw, ThemeLocalImageCode.dimensions);
    },
  ),
  (
    'rejects truncated images, incorrect lengths and trailing payload',
    () {
      for (final name in ['orientation.jpg', 'alpha.webp', 'palette.png']) {
        final bytes = photoFixture(name);
        rejectsPhoto(
          Uint8List.sublistView(bytes, 0, bytes.length - 1),
          ThemeLocalImageCode.invalid,
        );
        rejectsPhoto(
          Uint8List.fromList([...bytes, 0]),
          ThemeLocalImageCode.invalid,
        );
      }
      final raw = photoFixture('palette.png')..[30] ^= 1;
      rejectsPhoto(raw, ThemeLocalImageCode.invalid);
    },
  ),
  (
    'bounds local PNG IDAT against decoded rows before passing to the engine',
    () {
      Uint8List png(int uncompressed) {
        final head = Uint8List(13)
          ..[8] = 8
          ..[9] = 6;
        ByteData.sublistView(head)
          ..setUint32(0, 1)
          ..setUint32(4, 1);
        final out = BytesBuilder()..add(ThemePngBits.signature);
        ThemePngBits.addChunk(out, 'IHDR', head);
        ThemePngBits.addChunk(
          out,
          'IDAT',
          ZLibEncoder().convert(Uint8List(uncompressed)),
        );
        ThemePngBits.addChunk(out, 'IEND', []);
        return out.takeBytes();
      }

      checkPhoto(
        ThemePhotoHeader.inspect(png(5)).width == 1,
        'valid bounded stream',
      );
      rejectsPhoto(png(100000), ThemeLocalImageCode.invalid);
    },
  ),
  (
    'rejects a WebP canvas smaller than its coded frame',
    () {
      final raw = photoFixture('alpha.webp');
      checkPhoto(latin1.decode(raw.sublist(12, 16)) == 'VP8X', 'fixture shape');
      raw[24] = 0;
      rejectsPhoto(raw, ThemeLocalImageCode.invalid);
    },
  ),
];
