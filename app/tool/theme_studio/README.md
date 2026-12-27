# Portable theme boundary checks

The strict theme JSON, name, PNG and DEFLATE validators have no Flutter or
platform-channel dependency. From `app/`, run their shared test cases directly:

```sh
dart tool/theme_studio/verify_portable_primitives.dart
dart tool/theme_studio/verify_portable_codec.dart
```

Normal Flutter test discovery registers the same cases in
`test/services/theme_studio/portable_primitives_test.dart` and
`test/services/theme_studio/portable_codec_test.dart`. The codec fixtures include
the exact published Harbor Glass bytes and a derivative with tiny canonical
RGB and RGBA PNGs plus nonzero backdrop opacity, accepted by the offline
community-themes reference checker. Client-generated v1 exports use the same
checker-compatible format; canonical JSON formatting and key order may differ.
The local Studio v2 fixture `harbor-glass-studio-v2` additionally exercises
localized labels, component geometry and motion. It is intentionally not a
v1 gallery package; export keeps v2 unless the caller explicitly requests a
loss-acknowledged legacy conversion via the typed model.

The Unicode table used by `theme_text.dart` is modified/extracted Unicode
Character Database 15.0.0 data, generated offline by Python 3.12's `unicodedata`
(the version used by the Python catalog checker). Regenerate only with that
version, and review the resulting diff:

```sh
python3 -B tool/theme_studio/generate_theme_unicode_data.py
```

The generated `theme_unicode_data.dart` includes its Unicode copyright and
permission notice. The algorithm checks NFC rather than changing the supplied
name. Do not replace it with a lowercasing/combining-mark heuristic.

The PNG verifier accepts only the published static RGB/RGBA8 subset, verifies
CRC and exact zlib frame boundaries, and independently counts bounded decoded
rows/filters/Adler-32. Do not replace the frame walker with `ZLibDecoder.convert`
alone: the Dart decoder accepts trailing and truncated streams that the catalog
format rejects. No application/network code is called by this boundary.

## Local wallpaper selection

The native document picker bounds raw photos at 8 MiB and local v3 portable theme
documents at 4 MiB. The strict parser still caps v1/v2 at exactly 1,600,000 bytes. It does not hand provider URIs or display names
to Dart. The Android chooser offers PNG, JPEG and WebP files. The local photo
service checks each container's dimensions (at most 8192 per side and 16M
source pixels), rejects animation, and drops source metadata before decoding.
Only a bounded EXIF orientation number is used to orient the preview. The
result is a newly encoded, independently validated RGB/RGBA8 PNG with no
metadata, at most 1600 per side, 1.5M pixels and 512 KiB. Complex photos may be
resampled further to fit. Canonical portable PNGs already within that limit can
be retained byte-for-byte; the local picker does not broaden portable formats.

From `app/`, use the standalone and engine checks:

```sh
dart tool/theme_studio/verify_theme_file_boundary.dart
dart tool/theme_studio/verify_theme_photo_header.dart
dart tool/theme_studio/verify_theme_photo_png.dart
flutter test test/services/theme_studio/theme_local_image_codec_test.dart \
  test/services/theme_studio/theme_file_io_channel_test.dart
```

The Flutter checks exercise the actual image codec and the Dart side of the
document channel. Android activity integration and system chooser/Downloads
behavior still require Android CI and device verification.

## Local touch feedback clips (v3)

Local sound selection accepts only short RIFF/WAVE PCM16, 8–48 kHz, one or two
channels, 20–500 ms long, at most 512 KiB before parsing. It strips optional
chunks, downmixes and resamples, gently fades edges and caps peak amplitude;
no generic decoder is invoked. Portable clips have only the exact RIFF,
16-byte `fmt ` and `data` chunks, mono signed PCM16 at 24 kHz. Each has 480–12000
samples and an independently verified digest, byte count and canonical base64;
at most 24 clips and 512 KiB total. The v3 local JSON envelope can use 4 MiB,
128 keys per object, 4096 values and eight object levels. V1/v2 retain the old
exact byte/key/value/depth limits and the public catalog remains v1.

```sh
dart tool/theme_studio/verify_theme_wav.dart
dart tool/theme_studio/verify_theme_feedback_json.dart
dart tool/theme_studio/verify_portable_feedback_codec.dart
flutter test test/services/theme_studio/theme_file_io_channel_test.dart \
  test/services/theme_studio/theme_wav_test.dart \
  test/services/theme_studio/theme_feedback_json_test.dart \
  test/services/theme_studio/portable_feedback_codec_test.dart
```

The local chooser and portable codec do not play media. Android chooser
behavior remains a device/CI verification requirement.
