import 'dart:math' as math;
import 'dart:typed_data';

import 'strict_deflate_frame.dart';
import 'strict_theme_json.dart';
import 'theme_png_bits.dart';

enum ThemeLocalImageCode {
  tooLarge,
  unsupported,
  animated,
  dimensions,
  invalid,
  encoding,
}

/// Stable error codes only: never relay metadata or a decoder error to UI.
final class ThemeLocalImageException implements Exception {
  const ThemeLocalImageException(this.code);
  final ThemeLocalImageCode code;
}

enum ThemePhotoFormat { png, jpeg, webp }

final class ThemePhotoHeader {
  ThemePhotoHeader._(
    this.format,
    this.width,
    this.height,
    this.orientation,
    Uint8List sanitized,
  ) : bytes = sanitized.asUnmodifiableView();

  static const maxSourceBytes = 8 * 1024 * 1024;
  static const maxSourceSide = 8192;
  static const maxSourcePixels = 16000000;
  static const _maxChunks = 512;

  final ThemePhotoFormat format;
  final int width;
  final int height;

  /// The EXIF pose to apply ourselves after decoding metadata-free pixels.
  final int orientation;

  /// Only the pixel-bearing subset needed by the platform image decoder.
  final Uint8List bytes;

  static ThemePhotoHeader inspect(Uint8List raw) {
    if (raw.isEmpty) _invalid();
    if (raw.length > maxSourceBytes) {
      throw const ThemeLocalImageException(ThemeLocalImageCode.tooLarge);
    }
    if (_starts(raw, 0, ThemePngBits.signature)) return _png(raw);
    if (_starts(raw, 0, const [0xff, 0xd8])) return _jpeg(raw);
    if (_ascii(raw, 0, 'RIFF') && _ascii(raw, 8, 'WEBP')) return _webp(raw);
    throw const ThemeLocalImageException(ThemeLocalImageCode.unsupported);
  }

  static ThemePhotoHeader _png(Uint8List raw) {
    final stream = BytesBuilder(copy: false)..add(ThemePngBits.signature);
    final compressed = BytesBuilder(copy: false);
    final b = ByteData.sublistView(raw);
    var pos = 8;
    var chunks = 0;
    var orientation = 1;
    var width = 0, height = 0, depth = 0, color = 0, channels = 0;
    var interlaced = false, started = false, closed = false, done = false;
    var palette = 0, transparency = false;
    while (pos < raw.length) {
      if (++chunks > _maxChunks || raw.length - pos < 12 || done) _invalid();
      final length = b.getUint32(pos);
      final type = b.getUint32(pos + 4);
      final start = pos + 8;
      if (length > raw.length - start - 4) _invalid();
      final end = start + length;
      if (ThemePngBits.crc32(raw, pos + 4, end) != b.getUint32(end)) _invalid();
      if (type == 0x6163544c || type == 0x6663544c || type == 0x66644154) {
        _animated(); // acTL, fcTL, fdAT, regardless of their declared order.
      }
      if (chunks == 1 && type != 0x49484452) _invalid();
      if (started && type != 0x49444154) closed = true;
      var keep = true;
      switch (type) {
        case 0x49484452: // IHDR
          if (chunks != 1 || length != 13) _invalid();
          width = b.getUint32(start);
          height = b.getUint32(start + 4);
          _dimensions(width, height);
          depth = raw[start + 8];
          color = raw[start + 9];
          final (sampleCount, depths) = switch (color) {
            0 => (1, const [1, 2, 4, 8, 16]),
            2 => (3, const [8, 16]),
            3 => (1, const [1, 2, 4, 8]),
            4 => (2, const [8, 16]),
            6 => (4, const [8, 16]),
            _ => (0, const <int>[]),
          };
          channels = sampleCount;
          if (!depths.contains(depth) ||
              raw[start + 10] != 0 ||
              raw[start + 11] != 0 ||
              raw[start + 12] > 1) {
            _invalid();
          }
          interlaced = raw[start + 12] == 1;
        case 0x504c5445: // PLTE
          if (started ||
              palette != 0 ||
              color == 0 ||
              color == 4 ||
              length == 0 ||
              length > 768 ||
              length % 3 != 0) {
            _invalid();
          }
          palette = length ~/ 3;
          if (color == 3 && palette > 1 << depth) _invalid();
        case 0x74524e53: // tRNS
          final valid = switch (color) {
            0 => length == 2,
            2 => length == 6,
            3 => palette > 0 && length > 0 && length <= palette,
            _ => false,
          };
          if (started || transparency || !valid) _invalid();
          transparency = true;
        case 0x49444154: // IDAT
          if (closed || (color == 3 && palette == 0)) _invalid();
          started = true;
          compressed.add(Uint8List.sublistView(raw, start, end));
        case 0x49454e44: // IEND
          if (!started || compressed.isEmpty || length != 0) _invalid();
          done = true;
        default:
          // Known and unknown ancillary chunks are discarded before decode:
          // e.g. compressed color profiles/text and source metadata. Unknown
          // critical chunks cannot safely be ignored.
          for (var i = pos + 4; i < pos + 8; i++) {
            final c = raw[i];
            if (!(c >= 65 && c <= 90 || c >= 97 && c <= 122)) _invalid();
          }
          if (raw[pos + 4] & 32 == 0 || raw[pos + 6] & 32 != 0) _invalid();
          if (type == 0x65584966) orientation = _exif(raw, start, end); // eXIf
          keep = false;
      }
      if (keep) stream.add(Uint8List.sublistView(raw, pos, end + 4));
      pos = end + 4;
    }
    if (!done) _invalid();
    final stride = 1 + ((width * channels * depth + 7) >> 3);
    var inflated = stride * height;
    if (interlaced) {
      const passes = [
        (0, 0, 8, 8),
        (4, 0, 8, 8),
        (0, 4, 4, 8),
        (2, 0, 4, 4),
        (0, 2, 2, 4),
        (1, 0, 2, 2),
        (0, 1, 1, 2),
      ];
      inflated = 0;
      for (final (x, y, dx, dy) in passes) {
        if (width <= x || height <= y) continue;
        final columns = (width - x + dx - 1) ~/ dx;
        final rows = (height - y + dy - 1) ~/ dy;
        inflated += (1 + ((columns * channels * depth + 7) >> 3)) * rows;
      }
    }
    try {
      StrictDeflateFrame.verifyLocalPng(
        compressed.takeBytes(),
        expectedBytes: inflated,
        rowStride: interlaced ? null : stride,
      );
    } on ThemeFormatException {
      _invalid();
    }
    return ThemePhotoHeader._(
      ThemePhotoFormat.png,
      width,
      height,
      orientation,
      stream.takeBytes(),
    );
  }

  static ThemePhotoHeader _jpeg(Uint8List raw) {
    final stream = BytesBuilder(copy: false)..add(const [0xff, 0xd8]);
    final b = ByteData.sublistView(raw);
    var pos = 2, markers = 0, width = 0, height = 0, orientation = 1;
    var hasScan = false;
    var componentCount = 0;
    while (pos < raw.length) {
      if (++markers > _maxChunks || raw[pos++] != 0xff) _invalid();
      while (pos < raw.length && raw[pos] == 0xff) {
        pos++;
      }
      if (pos == raw.length) _invalid();
      final marker = raw[pos++];
      if (marker == 0xd9) {
        if (!hasScan || pos != raw.length) _invalid();
        stream.add(const [0xff, 0xd9]);
        return ThemePhotoHeader._(
          ThemePhotoFormat.jpeg,
          width,
          height,
          orientation,
          stream.takeBytes(),
        );
      }
      if (pos + 2 > raw.length) _invalid();
      final length = b.getUint16(pos);
      if (length < 2 || length > raw.length - pos) _invalid();
      final data = pos + 2, end = pos + length;
      var keep = true;
      if (marker == 0xc0 || marker == 0xc1 || marker == 0xc2) {
        if (width != 0 || length < 11 || raw[data] != 8) _invalid();
        height = b.getUint16(data + 1);
        width = b.getUint16(data + 3);
        _dimensions(width, height);
        componentCount = raw[data + 5];
        if ((componentCount != 1 &&
                componentCount != 3 &&
                componentCount != 4) ||
            length != 8 + 3 * componentCount) {
          _invalid();
        }
      } else if (marker == 0xda) {
        if (width == 0 || length < 8) _invalid();
        final count = raw[data];
        if (count < 1 || count > componentCount || length != 6 + 2 * count) {
          _invalid();
        }
        hasScan = true;
      } else if (marker >= 0xe0 && marker <= 0xef || marker == 0xfe) {
        // Preserve only two small color model markers (not thumbnails, ICC,
        // arbitrary APP segments or comments). Parse a safe orientation index
        // ourselves and strip the entire EXIF document.
        if (marker == 0xe1 &&
            end - data >= 6 &&
            _starts(raw, data, const [69, 120, 105, 102, 0, 0])) {
          orientation = _exif(raw, data + 6, end);
        }
        keep =
            (marker == 0xe0 &&
                length == 16 &&
                _starts(raw, data, const [74, 70, 73, 70, 0])) ||
            (marker == 0xee && length == 14 && _ascii(raw, data, 'Adobe'));
      } else if (marker != 0xc4 && marker != 0xdb && marker != 0xdd) {
        _invalid();
      }
      if (keep) {
        stream.add([0xff, marker]);
        stream.add(Uint8List.sublistView(raw, pos, end));
      }
      pos = end;
      if (marker == 0xda) {
        final start = pos;
        while (pos < raw.length) {
          if (raw[pos++] != 0xff) continue;
          final candidate = pos - 1;
          while (pos < raw.length && raw[pos] == 0xff) {
            pos++;
          }
          if (pos == raw.length) _invalid();
          final next = raw[pos];
          if (next == 0 || next >= 0xd0 && next <= 0xd7) {
            pos++;
            continue;
          }
          pos = candidate;
          break;
        }
        if (pos == raw.length || pos == start) _invalid();
        stream.add(Uint8List.sublistView(raw, start, pos));
      }
    }
    _invalid();
  }

  static ThemePhotoHeader _webp(Uint8List raw) {
    if (raw.length < 20) _invalid();
    final b = ByteData.sublistView(raw);
    if (b.getUint32(4, Endian.little) != raw.length - 8) _invalid();
    Uint8List? alpha, frame;
    var pos = 12, chunks = 0, orientation = 1;
    var canvasWidth = 0, canvasHeight = 0, flags = 0, width = 0, height = 0;
    var lossless = false;
    while (pos < raw.length) {
      if (++chunks > _maxChunks || raw.length - pos < 8) _invalid();
      final type = b.getUint32(pos);
      final length = b.getUint32(pos + 4, Endian.little);
      final data = pos + 8, end = data + length, padded = end + (length & 1);
      if (padded > raw.length || (padded != end && raw[end] != 0)) _invalid();
      switch (type) {
        case 0x414e494d: // ANIM
        case 0x414e4d46: // ANMF
          _animated();
        case 0x56503858: // VP8X
          if (chunks != 1 || length != 10) _invalid();
          flags = raw[data];
          if (flags & 2 != 0) _animated();
          if (flags & 0xc1 != 0 ||
              raw[data + 1] != 0 ||
              raw[data + 2] != 0 ||
              raw[data + 3] != 0) {
            _invalid();
          }
          canvasWidth = _u24(raw, data + 4) + 1;
          canvasHeight = _u24(raw, data + 7) + 1;
          _dimensions(canvasWidth, canvasHeight);
        case 0x414c5048: // ALPH
          if (canvasWidth == 0 ||
              flags & 0x10 == 0 ||
              frame != null ||
              alpha != null ||
              length < 2) {
            _invalid();
          }
          alpha = Uint8List.sublistView(raw, pos, padded);
        case 0x56503820: // VP8
        case 0x5650384c: // VP8L
          if (frame != null) _invalid();
          lossless = type == 0x5650384c;
          if (lossless) {
            if (alpha != null || length < 6 || raw[data] != 0x2f) _invalid();
            final bits = b.getUint32(data + 1, Endian.little);
            if (bits >> 29 != 0) _invalid();
            width = (bits & 0x3fff) + 1;
            height = ((bits >> 14) & 0x3fff) + 1;
          } else {
            if (length < 11 ||
                raw[data] & 1 != 0 ||
                !_starts(raw, data + 3, const [0x9d, 1, 0x2a])) {
              _invalid();
            }
            width = b.getUint16(data + 6, Endian.little) & 0x3fff;
            height = b.getUint16(data + 8, Endian.little) & 0x3fff;
          }
          _dimensions(width, height);
          if (canvasWidth != 0 &&
              (width != canvasWidth || height != canvasHeight)) {
            _invalid();
          }
          frame = Uint8List.sublistView(raw, pos, padded);
        case 0x45584946: // EXIF
          final wrapped =
              length >= 6 &&
              _starts(raw, data, const [69, 120, 105, 102, 0, 0]);
          orientation = _exif(raw, data + (wrapped ? 6 : 0), end);
        default:
          // Gallery files must not deliver ICC profiles, XMP or unrecognized
          // extension chunks to the image decoder.
          break;
      }
      pos = padded;
    }
    if (frame == null || (!lossless && flags & 0x10 != 0 && alpha == null)) {
      _invalid();
    }
    final stream = BytesBuilder(copy: false)..add('WEBP'.codeUnits);
    if (canvasWidth != 0) {
      stream.add('VP8X'.codeUnits);
      stream.add([10, 0, 0, 0, flags & 0x10, 0, 0, 0]);
      for (final v in [width - 1, height - 1]) {
        stream.add([v & 255, (v >> 8) & 255, v >> 16]);
      }
    }
    if (alpha != null) stream.add(alpha);
    stream.add(frame);
    final body = stream.takeBytes();
    final header = Uint8List(8)..setRange(0, 4, 'RIFF'.codeUnits);
    ByteData.sublistView(header).setUint32(4, body.length, Endian.little);
    return ThemePhotoHeader._(
      ThemePhotoFormat.webp,
      width,
      height,
      orientation,
      (BytesBuilder(copy: false)
            ..add(header)
            ..add(body))
          .takeBytes(),
    );
  }

  static int _exif(Uint8List raw, int start, int end) {
    // Read only orientation from IFD0, no links, strings, thumbnail or IFDs.
    if (end - start < 8) return 1;
    final b = ByteData.sublistView(raw, start, end);
    final endian = switch (b.getUint16(0)) {
      0x4949 => Endian.little,
      0x4d4d => Endian.big,
      _ => null,
    };
    if (endian == null || b.getUint16(2, endian) != 42) return 1;
    final offset = b.getUint32(4, endian);
    if (offset < 8 || offset > b.lengthInBytes - 2) return 1;
    final entries = math.min(
      256,
      math.min(
        b.getUint16(offset, endian),
        (b.lengthInBytes - offset - 2) ~/ 12,
      ),
    );
    for (var index = 0; index < entries; index++) {
      final i = offset + 2 + index * 12;
      if (b.getUint16(i, endian) != 274) continue;
      if (b.getUint16(i + 2, endian) != 3 || b.getUint32(i + 4, endian) != 1) {
        return 1;
      }
      final orientation = b.getUint16(i + 8, endian);
      return orientation >= 1 && orientation <= 8 ? orientation : 1;
    }
    return 1;
  }

  static bool _starts(Uint8List raw, int pos, List<int> prefix) {
    if (pos + prefix.length > raw.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (raw[pos + i] != prefix[i]) return false;
    }
    return true;
  }

  static bool _ascii(Uint8List raw, int pos, String value) =>
      _starts(raw, pos, value.codeUnits);

  static int _u24(Uint8List raw, int start) =>
      raw[start] | (raw[start + 1] << 8) | (raw[start + 2] << 16);

  static void _dimensions(int width, int height) {
    if (width < 1 ||
        height < 1 ||
        width > maxSourceSide ||
        height > maxSourceSide ||
        width * height > maxSourcePixels) {
      throw const ThemeLocalImageException(ThemeLocalImageCode.dimensions);
    }
  }

  static Never _invalid() =>
      throw const ThemeLocalImageException(ThemeLocalImageCode.invalid);
  static Never _animated() =>
      throw const ThemeLocalImageException(ThemeLocalImageCode.animated);
}
