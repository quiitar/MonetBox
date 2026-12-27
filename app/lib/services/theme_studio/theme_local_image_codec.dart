import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../models/theme_profile.dart';
import 'canonical_png.dart';
import 'portable_theme_codec.dart';
import 'theme_photo_header.dart';
import 'theme_photo_png.dart';
import 'theme_png_bits.dart';

export 'theme_photo_header.dart'
    show ThemeLocalImageCode, ThemeLocalImageException;

/// A *local selection* converter, not another portable parser. Decode just
/// one preflight-bounded, metadata-free photo and store only independently
/// verified canonical static PNG pixels. No file path or chooser name enters
/// this API. Preview and export deliberately consume the same verified pixels.
abstract final class ThemeLocalImageCodec {
  static Future<ThemeBackground> normalizeBackground(Uint8List bytes) async {
    if (bytes.isEmpty) {
      throw const ThemeLocalImageException(ThemeLocalImageCode.invalid);
    }
    if (bytes.length > ThemePhotoHeader.maxSourceBytes) {
      throw const ThemeLocalImageException(ThemeLocalImageCode.tooLarge);
    }

    // Reuse already-canonical, capped PNGs without resampling or re-encoding.
    // On validator rejection, the separate local PNG preflight is mandatory.
    final snapshot = Uint8List.fromList(bytes);
    final signature = ThemePngBits.signature;
    if (bytes.length >= signature.length &&
        bytes.length <= CanonicalPng.maxBytes &&
        Iterable<int>.generate(
          signature.length,
        ).every((i) => snapshot[i] == signature[i])) {
      try {
        return await PortableThemeCodec.decodeBackground(snapshot);
      } on ThemeFormatException {
        // A normal photo usually has metadata instead of the portable subset.
      }
    }

    final parsed = await _inspect(snapshot);
    final (rgba, width, height) = await _pixels(parsed);
    return _portable(rgba, width, height, parsed.orientation);
  }

  static Future<ThemePhotoHeader> _inspect(Uint8List snapshot) async {
    try {
      return await Isolate.run(() => ThemePhotoHeader.inspect(snapshot));
    } on ThemeLocalImageException {
      rethrow;
    } catch (_) {
      throw const ThemeLocalImageException(ThemeLocalImageCode.invalid);
    }
  }

  static Future<(Uint8List, int, int)> _pixels(ThemePhotoHeader photo) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(photo.bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (descriptor.width != photo.width ||
          descriptor.height != photo.height) {
        _invalid();
      }
      final scale = math.min(
        1.0,
        math.min(
          CanonicalPng.maxSide / math.max(photo.width, photo.height),
          math.sqrt(CanonicalPng.maxPixels / (photo.width * photo.height)),
        ),
      );
      final width = math.max(1, (photo.width * scale).floor());
      final height = math.max(1, (photo.height * scale).floor());
      codec = await descriptor.instantiateCodec(
        targetWidth: width,
        targetHeight: height,
      );
      if (codec.frameCount != 1) {
        throw const ThemeLocalImageException(ThemeLocalImageCode.animated);
      }
      image = (await codec.getNextFrame()).image;
      if (image.width != width || image.height != height) _invalid();
      final rgb = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      if (rgb == null || rgb.lengthInBytes != width * height * 4) _invalid();
      return (Uint8List.sublistView(rgb), width, height);
    } on ThemeLocalImageException {
      rethrow;
    } catch (_) {
      _invalid();
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  static Future<ThemeBackground> _portable(
    Uint8List rgba,
    int width,
    int height,
    int orientation,
  ) async {
    try {
      final png = await Isolate.run(
        () => ThemePhotoPng.encodeFit(rgba, width, height, orientation),
      );
      return await PortableThemeCodec.decodeBackground(png);
    } on ThemeLocalImageException {
      rethrow;
    } catch (_) {
      throw const ThemeLocalImageException(ThemeLocalImageCode.encoding);
    }
  }

  static Never _invalid() =>
      throw const ThemeLocalImageException(ThemeLocalImageCode.invalid);
}
