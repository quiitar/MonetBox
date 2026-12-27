import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/url_launcher.dart';
import 'package:lxbox/vpn/platform_channels.dart';

const _utils = MethodChannel(PlatformChannels.utils);
const _groups = ['accent1', 'accent2', 'accent3', 'neutral1', 'neutral2'];
const _tones = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 99, 100];

/// Distinct opaque test colors exercise the MethodChannel's signed Android
/// int and Dart's unsigned ARGB representation without relying on a device.
Map<String, Map<String, int>> _fullPalettes({bool signed = false}) => {
  for (var group = 0; group < _groups.length; group++)
    _groups[group]: {
      for (final tone in _tones)
        '$tone': signed
            ? (0xff000000 | ((group + 1) << 16) | (tone << 8) | tone).toSigned(
                32,
              )
            : 0xff000000 | ((group + 1) << 16) | (tone << 8) | tone,
    },
};

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  Object? accent;
  Object? palettes;
  bool unavailable = false;

  setUp(() {
    accent = null;
    palettes = null;
    unavailable = false;
    messenger.setMockMethodCallHandler(_utils, (call) async {
      if (unavailable) {
        throw PlatformException(code: 'unavailable');
      }
      switch (call.method) {
        case 'systemAccentColor':
          return accent;
        case 'systemTonalPalettes':
          return palettes;
        default:
          throw MissingPluginException();
      }
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(_utils, null);
  });

  test(
    'signed and unsigned opaque native accents preserve exact color',
    () async {
      const expected = Color(0xff146c91);
      accent = 0xff146c91.toSigned(32);
      expect(await UrlLauncher.systemAccentColor(), expected);
      accent = 0xff146c91;
      expect(await UrlLauncher.systemAccentColor(), expected);
    },
  );

  test(
    'invalid accent payloads are unavailable, never masked into a color',
    () async {
      for (final value in <Object?>[
        null,
        0x00146c91,
        0x7f146c91,
        0x1ff146c91,
        -0x100000001,
        '4279528593',
        42.0,
        {'color': 0xff146c91},
      ]) {
        accent = value;
        expect(await UrlLauncher.systemAccentColor(), isNull, reason: '$value');
      }
    },
  );

  test(
    'full Android native palettes preserve every tone as unsigned ARGB',
    () async {
      final expected = _fullPalettes();
      palettes = _fullPalettes(signed: true);
      expect(await UrlLauncher.systemTonalPalettes(), expected);
      palettes = _fullPalettes();
      expect(await UrlLauncher.systemTonalPalettes(), expected);
    },
  );

  test('incomplete palettes never mix native and fallback roles', () async {
    final missingGroup = _fullPalettes()..remove('accent3');
    final missingContainerTone = _fullPalettes();
    missingContainerTone['accent2']!.remove('90');
    final missingSurfaceTone = _fullPalettes();
    missingSurfaceTone['neutral1']!.remove('80');

    for (final value in <Object?>[
      null,
      <String, Object?>{},
      {
        'accent1': {'40': 0xff146c91},
      },
      missingGroup,
      missingContainerTone,
      missingSurfaceTone,
    ]) {
      palettes = value;
      expect(await UrlLauncher.systemTonalPalettes(), isNull, reason: '$value');
    }
  });

  test(
    'malformed transport or nested records do not escape or mix roles',
    () async {
      final full = _fullPalettes();
      for (final value in <Object?>[
        'bad palette',
        [full],
        {
          ...full,
          1: {'40': 0xff146c91},
        },
        {...full, 'accent1': null},
        {
          ...full,
          'neutral1': [0xff146c91],
        },
        {
          ...full,
          'accent1': {...full['accent1']!, 40: 0xff146c91},
        },
        {
          ...full,
          'accent2': {...full['accent2']!, '90': 'bad'},
        },
        {
          ...full,
          'accent3': {...full['accent3']!, '90': 42.0},
        },
        {
          ...full,
          'neutral1': {...full['neutral1']!, '80': 0x80146c91},
        },
        {
          ...full,
          'neutral2': {...full['neutral2']!, '60': 0x1ff146c91},
        },
        {
          ...full,
          'neutral2': {...full['neutral2']!, '60': -0x100000001},
        },
      ]) {
        palettes = value;
        expect(
          await UrlLauncher.systemTonalPalettes(),
          isNull,
          reason: '$value',
        );
      }
    },
  );

  test(
    'a valid accent remains usable when full native palette is absent',
    () async {
      accent = 0xff146c91.toSigned(32);
      palettes = {
        'accent1': {'40': 0xff146c91},
      };
      expect(await UrlLauncher.systemAccentColor(), const Color(0xff146c91));
      expect(await UrlLauncher.systemTonalPalettes(), isNull);
    },
  );

  test(
    'missing or unavailable platform returns null for both methods',
    () async {
      unavailable = true;
      expect(await UrlLauncher.systemAccentColor(), isNull);
      expect(await UrlLauncher.systemTonalPalettes(), isNull);
      messenger.setMockMethodCallHandler(_utils, null);
      expect(await UrlLauncher.systemAccentColor(), isNull);
      expect(await UrlLauncher.systemTonalPalettes(), isNull);
    },
  );

  test(
    'successive reads reflect new wallpaper rather than a cached palette',
    () async {
      palettes = _fullPalettes();
      expect(await UrlLauncher.systemTonalPalettes(), _fullPalettes());
      final newWallpaper = _fullPalettes();
      newWallpaper['accent1']!['40'] = 0xff923a72;
      palettes = newWallpaper;
      expect(await UrlLauncher.systemTonalPalettes(), newWallpaper);
    },
  );
}
