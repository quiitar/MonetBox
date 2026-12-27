import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../models/theme_profile.dart';
import 'canonical_png.dart';
import 'canonical_wav.dart';
import 'theme_local_sound_codec.dart' show ThemeLocalSoundCodec;
import 'strict_theme_json.dart';
import 'theme_text.dart';

export 'strict_theme_json.dart' show ThemeFormatException, ThemeFormatCode;

/// The complete offline validation boundary for imported or exported portable
/// themes. The model's map constructor alone does not prove lexically strict
/// JSON, exact Unicode or image integrity. All untrusted input goes through
/// this codec before a profile can be staged, saved, previewed or applied.
/// No I/O, settings mutation, network, native plugin or image renderer here.
abstract final class PortableThemeCodec {
  /// Validate a canonical static PNG for portable storage. Local gallery
  /// photos pass a separate bounded normalization step before reaching here;
  /// an arbitrary photo container is never accepted into a portable profile.
  static Future<ThemeBackground> decodeBackground(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > ThemeBackground.maxBytes) {
      throw const ThemeFormatException(ThemeFormatCode.tooLarge);
    }
    final snapshot = Uint8List.fromList(bytes);
    return _run(() {
      final info = CanonicalPng.validate(snapshot);
      return ThemeBackground(
        mimeType: 'image/png',
        bytes: snapshot.length,
        sha256: sha256.convert(snapshot).toString(),
        width: info.width,
        height: info.height,
        data: base64Encode(snapshot),
      );
    });
  }

  /// For previews, the caller can cache these immutable, independently
  /// validated bytes. Never decode arbitrary base64 in a widget build.
  static Future<Uint8List> verifiedBackgroundBytes(
    ThemeBackground background,
  ) => _run(() => _validatedBackgroundBytes(background).asUnmodifiableView());

  /// Convert an explicit local PCM file in one bounded worker. The typed
  /// local selection error remains available to the editor; no decoder
  /// metadata, file name, path or exception message becomes a label.
  static Future<ThemeFeedbackClip> normalizeSound(Uint8List bytes) async {
    if (bytes.length > ThemeLocalSoundCodec.maxSourceBytes) {
      throw const ThemeLocalSoundException(ThemeLocalSoundCode.tooLarge);
    }
    final snapshot = Uint8List.fromList(bytes);
    try {
      return await Isolate.run(
        () => _clipFromCanonical(ThemeLocalSoundCodec.normalize(snapshot)),
      );
    } on ThemeLocalSoundException {
      rethrow;
    } catch (_) {
      throw const ThemeLocalSoundException(ThemeLocalSoundCode.invalid);
    }
  }

  /// Canonical external clips are checked, never normalized on portable
  /// import: their exact bytes and digest are part of the portable contract.
  static Future<ThemeFeedbackClip> decodeSound(Uint8List bytes) async {
    if (bytes.length > CanonicalWav.maxBytes) {
      throw const ThemeFormatException(ThemeFormatCode.tooLarge);
    }
    final snapshot = Uint8List.fromList(bytes);
    return _run(() => _clipFromCanonical(snapshot));
  }

  static Future<Uint8List> verifiedSoundBytes(ThemeFeedbackClip clip) =>
      _run(() => _validatedSoundBytes(clip).asUnmodifiableView());

  static ThemeFeedbackClip _clipFromCanonical(Uint8List bytes) =>
      ThemeFeedbackClip(
        mimeType: ThemeFeedbackClip.wavMimeType,
        bytes: bytes.length,
        sha256: sha256.convert(bytes).toString(),
        sampleCount: _wavSampleCount(bytes),
        data: base64Encode(bytes),
      );

  static int _wavSampleCount(Uint8List bytes) {
    try {
      return CanonicalWav.validate(bytes);
    } on ThemeLocalSoundException {
      throw const ThemeFormatException(ThemeFormatCode.invalidProfile);
    }
  }

  static Future<ThemeProfile> decode(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > ThemeProfile.maxFeedbackManifestBytes) {
      throw const ThemeFormatException(ThemeFormatCode.tooLarge);
    }
    // Capture the exact bytes before yielding, even if a caller later mutates
    // its input buffer. Heavy parsing, hashing and decompression run off-main.
    final snapshot = Uint8List.fromList(bytes);
    return _run(() => _decode(snapshot));
  }

  static Future<Uint8List> encode(ThemeProfile profile) => _run(() {
    // Serialize only the typed portable envelope, recursively sorted for stable
    // revision digests. Never clone arbitrary settings or a local profile ID.
    final raw = Uint8List.fromList(
      utf8.encode(
        '${const JsonEncoder.withIndent('  ').convert(_sorted(profile.toJson()))}\n',
      ),
    );
    // Export is the same trust boundary. A structurally constructed profile
    // can still contain non-NFC names, false hashes or invalid PNG bytes.
    _decode(raw);
    return raw;
  });

  static Future<T> _run<T>(T Function() task) async {
    try {
      return await Isolate.run(task);
    } on ThemeFormatException {
      rethrow;
    } catch (_) {
      // A platform/worker failure must not leak parser or input content.
      throw const ThemeFormatException(ThemeFormatCode.processingFailed);
    }
  }

  static Object? _sorted(Object? value) {
    if (value is Map<String, Object?>) {
      final keys = value.keys.toList()..sort();
      return <String, Object?>{
        for (final key in keys) key: _sorted(value[key]),
      };
    }
    return value;
  }

  static ThemeProfile _decode(Uint8List raw) {
    final document = parseStrictLocalThemeJson(raw);
    if (document['format'] != ThemeProfile.format) {
      throw const ThemeFormatException(ThemeFormatCode.invalidProfile);
    }
    final version = document['schemaVersion'];
    if (version != ThemeProfile.schemaVersion &&
        version != ThemeProfile.personalizedSchemaVersion &&
        version != ThemeProfile.feedbackSchemaVersion) {
      throw const ThemeFormatException(ThemeFormatCode.unsupportedVersion);
    }
    final name = document['name'];
    if (name is String) validateThemeName(name);
    final ThemeProfile profile;
    try {
      profile = ThemeProfile.fromJson(document);
    } on ThemeProfileFormatException {
      throw const ThemeFormatException(ThemeFormatCode.invalidProfile);
    }
    // V2 is the local Studio extension. Its allowlisted shape/motion IDs and
    // language map structure were checked by the strict model. The same
    // Unicode/NFC boundary still applies to *every* locale's label. V1 has
    // no personalization object and the public gallery contract remains V1.
    for (final entry in profile.personalization.labels.entries) {
      for (final label in entry.value.values) {
        validateThemeName(label, maxScalars: entry.key.maxCodePoints);
      }
    }
    var decodedTotal = 0;
    for (final background in [
      profile.light.background,
      profile.dark.background,
    ]) {
      if (background == null) continue;
      decodedTotal += _validatedBackgroundBytes(background).length;
    }
    if (decodedTotal > ThemeProfile.maxTotalMediaBytes) {
      throw const ThemeFormatException(ThemeFormatCode.tooLarge);
    }
    // Separate v3 audio budget: never expand either v1/v2 image limit or
    // their JSON envelope. Even unreferenced clips pass the same hash and
    // canonical WAV verification before a profile can be staged or exported.
    var audioTotal = 0;
    if (profile.feedback.clips.length > ThemeFeedback.maxClips) {
      throw const ThemeFormatException(ThemeFormatCode.tooLarge);
    }
    for (final entry in profile.feedback.clips.entries) {
      if (entry.key != entry.value.sha256) {
        throw const ThemeFormatException(ThemeFormatCode.integrityMismatch);
      }
      audioTotal += _validatedSoundBytes(entry.value).length;
      if (audioTotal > ThemeFeedback.maxTotalClipBytes) {
        throw const ThemeFormatException(ThemeFormatCode.tooLarge);
      }
    }
    return profile;
  }

  static Uint8List _validatedSoundBytes(ThemeFeedbackClip clip) {
    const mismatch = ThemeFormatException(ThemeFormatCode.integrityMismatch);
    if (clip.mimeType != ThemeFeedbackClip.wavMimeType ||
        clip.bytes < CanonicalWav.headerBytes + 2 * CanonicalWav.minSamples ||
        clip.bytes > CanonicalWav.maxBytes ||
        clip.bytes != CanonicalWav.headerBytes + 2 * clip.sampleCount ||
        clip.data.length != 4 * ((clip.bytes + 2) ~/ 3)) {
      throw mismatch;
    }
    final Uint8List data;
    try {
      data = base64Decode(clip.data);
    } on FormatException {
      throw mismatch;
    }
    if (data.length != clip.bytes ||
        base64Encode(data) != clip.data ||
        sha256.convert(data).toString() != clip.sha256) {
      throw mismatch;
    }
    if (_wavSampleCount(data) != clip.sampleCount) throw mismatch;
    return data;
  }

  static Uint8List _validatedBackgroundBytes(ThemeBackground background) {
    const mismatch = ThemeFormatException(ThemeFormatCode.integrityMismatch);
    if (background.bytes < 1 ||
        background.bytes > ThemeBackground.maxBytes ||
        background.data.length != 4 * ((background.bytes + 2) ~/ 3)) {
      throw mismatch;
    }
    final Uint8List data;
    try {
      data = base64Decode(background.data);
    } on FormatException {
      throw mismatch;
    }
    // Re-encoding is essential: base64 decoders can accept noncanonical
    // unused padding bits that still decode to the same hashed bytes.
    if (data.length != background.bytes ||
        base64Encode(data) != background.data ||
        sha256.convert(data).toString() != background.sha256) {
      throw mismatch;
    }
    final info = CanonicalPng.validate(data);
    if (info.width != background.width || info.height != background.height) {
      throw mismatch;
    }
    return data;
  }
}
