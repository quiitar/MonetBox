import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'canonical_png.dart';
import 'theme_photo_header.dart';
import 'theme_png_bits.dart';

/// Encodes bounded, straight-sRGBA8 pixels, never the source container. Runs
/// off the UI isolate; the only PNG chunks we create are IHDR, IDAT and IEND.
abstract final class ThemePhotoPng {
  static Uint8List encodeFit(Uint8List rgba, int width, int height, int pose) {
    if (width < 1 ||
        height < 1 ||
        width > CanonicalPng.maxSide ||
        height > CanonicalPng.maxSide ||
        width * height > CanonicalPng.maxPixels ||
        rgba.length != width * height * 4 ||
        pose < 1 ||
        pose > 8) {
      _failed();
    }
    final (original, originalWidth, originalHeight) = _oriented(
      rgba,
      width,
      height,
      pose,
    );
    var w = originalWidth, h = originalHeight;
    var current = original;
    while (true) {
      final result = _encode(current, w, h);
      if (result != null) return result;
      // Preserve aspect ratio. Re-sample from the original bounded raster, not
      // the previous attempt. 6–7 iterations at worst for high-entropy photos.
      final longest = math.max(w, h);
      if (longest <= 1) _failed();
      final next = math.max(1, (longest * 0.78).floor());
      if (originalWidth >= originalHeight) {
        w = next;
        h = math.max(1, (originalHeight * next / originalWidth).round());
      } else {
        h = next;
        w = math.max(1, (originalWidth * next / originalHeight).round());
      }
      current = _resample(original, originalWidth, originalHeight, w, h);
    }
  }

  static (Uint8List, int, int) _oriented(
    Uint8List rgba,
    int width,
    int height,
    int pose,
  ) {
    if (pose == 1) return (rgba, width, height);
    final transpose = pose >= 5;
    final outputWidth = transpose ? height : width;
    final outputHeight = transpose ? width : height;
    final out = Uint8List(rgba.length);
    for (var y = 0; y < outputHeight; y++) {
      for (var x = 0; x < outputWidth; x++) {
        final (sx, sy) = switch (pose) {
          2 => (width - 1 - x, y),
          3 => (width - 1 - x, height - 1 - y),
          4 => (x, height - 1 - y),
          5 => (y, x),
          6 => (y, height - 1 - x),
          7 => (width - 1 - y, height - 1 - x),
          _ => (width - 1 - y, x), // 8
        };
        final source = (sy * width + sx) * 4;
        final target = (y * outputWidth + x) * 4;
        for (var c = 0; c < 4; c++) {
          out[target + c] = rgba[source + c];
        }
      }
    }
    return (out, outputWidth, outputHeight);
  }

  // Area-sample non-overlapping source boxes. Weight colors by alpha to avoid
  // fringes around transparency when shrinking a user photograph.
  static Uint8List _resample(Uint8List source, int sw, int sh, int w, int h) {
    final out = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      final y0 = y * sh ~/ h, y1 = (y + 1) * sh ~/ h;
      for (var x = 0; x < w; x++) {
        final x0 = x * sw ~/ w, x1 = (x + 1) * sw ~/ w;
        var a = 0, r = 0, g = 0, b = 0;
        for (var sy = y0; sy < y1; sy++) {
          for (var sx = x0; sx < x1; sx++) {
            final i = (sy * sw + sx) * 4;
            final alpha = source[i + 3];
            a += alpha;
            r += source[i] * alpha;
            g += source[i + 1] * alpha;
            b += source[i + 2] * alpha;
          }
        }
        final i = (y * w + x) * 4;
        final count = (x1 - x0) * (y1 - y0);
        out[i + 3] = (a + count ~/ 2) ~/ count;
        if (a == 0) continue;
        out[i] = (r + a ~/ 2) ~/ a;
        out[i + 1] = (g + a ~/ 2) ~/ a;
        out[i + 2] = (b + a ~/ 2) ~/ a;
      }
    }
    return out;
  }

  static Uint8List? _encode(Uint8List rgba, int w, int h) {
    var channels = 3;
    for (var i = 3; i < rgba.length; i += 4) {
      if (rgba[i] != 255) {
        channels = 4;
        break;
      }
    }
    final stride = w * channels;
    final filtered = Uint8List(h * (stride + 1));
    var previous = Uint8List(stride);
    var row = Uint8List(stride);
    final trial = Uint8List(stride);
    for (var y = 0; y < h; y++) {
      var j = 0;
      final finish = (y + 1) * w * 4;
      for (var i = y * w * 4; i < finish; i += 4) {
        for (var c = 0; c < channels; c++) {
          row[j++] = rgba[i + c];
        }
      }
      final offset = y * (stride + 1);
      var best = 128 * stride + 1;
      // Adapt among None, Sub, Up and Paeth. Encode fully opaque images in
      // RGB; no alpha channel is wasted on a camera photograph.
      for (final filter in const [0, 1, 2, 4]) {
        var score = 0;
        for (var i = 0; i < stride; i++) {
          final left = i < channels ? 0 : row[i - channels];
          final up = previous[i];
          final diagonal = i < channels ? 0 : previous[i - channels];
          final prediction = switch (filter) {
            0 => 0,
            1 => left,
            2 => up,
            _ => _paeth(left, up, diagonal),
          };
          final delta = (row[i] - prediction) & 255;
          trial[i] = delta;
          score += delta < 128 ? delta : 256 - delta;
        }
        if (score >= best) continue;
        best = score;
        filtered[offset] = filter;
        filtered.setRange(offset + 1, offset + 1 + stride, trial);
      }
      final swap = previous;
      previous = row;
      row = swap;
    }
    final compressed = ZLibEncoder(level: 6).convert(filtered);
    // 8 signature + 25 IHDR + 12 IDAT envelope + 12 IEND.
    if (compressed.length + 57 > CanonicalPng.maxBytes) return null;
    final head = Uint8List(13)
      ..[8] = 8
      ..[9] = channels == 3 ? 2 : 6;
    ByteData.sublistView(head)
      ..setUint32(0, w)
      ..setUint32(4, h);
    final out = BytesBuilder(copy: false)..add(ThemePngBits.signature);
    ThemePngBits.addChunk(out, 'IHDR', head);
    ThemePngBits.addChunk(out, 'IDAT', compressed);
    ThemePngBits.addChunk(out, 'IEND', const []);
    return out.takeBytes();
  }

  static int _paeth(int left, int up, int diagonal) {
    final p = left + up - diagonal;
    final pa = (p - left).abs(), pb = (p - up).abs(), pc = (p - diagonal).abs();
    if (pa <= pb && pa <= pc) return left;
    return pb <= pc ? up : diagonal;
  }

  static Never _failed() =>
      throw const ThemeLocalImageException(ThemeLocalImageCode.encoding);
}
