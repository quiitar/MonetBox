import 'dart:convert';
import 'dart:typed_data';

import 'package:lxbox/services/theme_studio/strict_theme_json.dart';

import 'portable_primitives_cases.dart' show check, rejects, bytes;

Uint8List paddedFeedbackJson(int version, int size) {
  final head = utf8.encode('{"schemaVersion":$version}');
  return Uint8List(size)
    ..fillRange(0, size, 0x20)
    ..setRange(0, head.length, head);
}

String _wide(int version, int count) => jsonEncode({
  'schemaVersion': version,
  'actions': {for (var i = 0; i < count; i++) 'a$i': true},
});
String _many(int version, int groups, int count) => jsonEncode({
  'schemaVersion': version,
  for (var i = 0; i < groups; i++)
    'g$i': {for (var j = 0; j < count; j++) 'k$j': true},
});

final themeFeedbackJsonCases = <(String, void Function())>[
  (
    'only explicit v3 can expand manifest byte budget; old direct reader remains strict',
    () {
      for (final version in [1, 2]) {
        check(
          parseStrictLocalThemeJson(
                paddedFeedbackJson(version, 1600000),
              )['schemaVersion'] ==
              version,
          'legacy exact cap',
        );
        rejects(
          () => parseStrictLocalThemeJson(paddedFeedbackJson(version, 1600001)),
          code: ThemeFormatCode.tooLarge,
        );
      }
      check(
        parseStrictLocalThemeJson(
              paddedFeedbackJson(3, 4 * 1024 * 1024),
            )['schemaVersion'] ==
            3,
        'v3 cap',
      );
      rejects(
        () => parseStrictLocalThemeJson(
          paddedFeedbackJson(3, 4 * 1024 * 1024 + 1),
        ),
        code: ThemeFormatCode.tooLarge,
      );
      rejects(
        () => parseStrictThemeJson(paddedFeedbackJson(3, 1600001)),
        code: ThemeFormatCode.tooLarge,
      );
      rejects(
        () => parseStrictLocalThemeJson(Uint8List(1600001)),
        code: ThemeFormatCode.tooLarge,
      );
      rejects(
        () => parseStrictLocalThemeJson(paddedFeedbackJson(4, 1600001)),
        code: ThemeFormatCode.tooLarge,
      );
    },
  ),
  (
    'legacy keys/value limits unchanged; v3 supports full per-control configuration within new budget',
    () {
      for (final version in [1, 2]) {
        rejects(() => parseStrictLocalThemeJson(bytes(_wide(version, 65))));
        rejects(() => parseStrictLocalThemeJson(bytes(_many(version, 9, 60))));
      }
      check(
        (parseStrictLocalThemeJson(bytes(_wide(3, 128)))['actions'] as Map)
                .length ==
            128,
        'v3 action width',
      );
      check(
        parseStrictLocalThemeJson(bytes(_many(3, 30, 120)))['schemaVersion'] ==
            3,
        'v3 full draft value count',
      );
      rejects(() => parseStrictLocalThemeJson(bytes(_wide(3, 129))));
      rejects(() => parseStrictLocalThemeJson(bytes(_many(3, 35, 120))));
    },
  ),
  (
    'v3 does not loosen duplicate, array, strict integer, Unicode or depth constraints',
    () {
      for (final text in [
        '{"schemaVersion":3,"schema\\u0056ersion":3}',
        '{"schemaVersion":3,"feedback":{"x":1,"\\u0078":2}}',
        '{"schemaVersion":3,"x":[1]}',
        '{"schemaVersion":3.0}',
        '{"schemaVersion":3,"x":1e2}',
        '{"schemaVersion":3,"x":"\\ud800"}',
        '{"schemaVersion":3,"x":${'{"a":' * 8}0${'}' * 8}}',
      ]) {
        rejects(() => parseStrictLocalThemeJson(bytes(text)));
      }
      // Escaped version key is the same decoded key, not a bypass.
      check(
        parseStrictLocalThemeJson(
              bytes('{"schema\\u0056ersion":3}'),
            )['schemaVersion'] ==
            3,
        'decoded version key',
      );
    },
  ),
];
