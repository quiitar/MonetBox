import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/main.dart' show ThemeNotifier;
import 'package:lxbox/models/home_design.dart';
import 'package:lxbox/ui/theme/client_design.dart';
import 'package:lxbox/services/settings_storage.dart';
import 'package:lxbox/vpn/platform_channels.dart';
import 'package:lxbox/widgets/app_theme_seed.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/android_tonal_palette_fixture.dart';

void main() {
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const utils = MethodChannel(PlatformChannels.utils);
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const wallpaper = Color(0xFF087D71);
  late ThemeNotifier notifier;
  late int? platformAccent;
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('monetbox_palette_');
    SharedPreferences.setMockInitialValues({});
    messenger.setMockMethodCallHandler(paths, (_) async => directory.path);
    platformAccent = wallpaper.toARGB32();
    messenger.setMockMethodCallHandler(
      utils,
      (call) async =>
          call.method == 'systemAccentColor' ? platformAccent : null,
    );
    SettingsStorage.resetCacheForTesting();
    notifier = ThemeNotifier();
  });

  tearDown(() async {
    notifier.dispose();
    SettingsStorage.saveObserver = null;
    SettingsStorage.resetCacheForTesting();
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(utils, null);
    await directory.delete(recursive: true);
  });

  test(
    'legacy mode combination and unknown palette load without a rewrite',
    () async {
      await SettingsStorage.setNativeThemeMode('system');
      await SettingsStorage.setVar('amoled_dark', 'true');
      await SettingsStorage.setVar('theme_accent_preset', 'future_palette');
      final writes = <Object>[];
      SettingsStorage.saveObserver = writes.add;
      await notifier.load();

      expect(notifier.appearanceMode, ExpressiveAppearance.system);
      expect(notifier.amoled, isTrue);
      expect(notifier.accentPreset, AccentPreset.copper);
      expect(notifier.seed, kAppSeedColor);
      expect(writes, isEmpty);
      expect(
        await SettingsStorage.getVar('theme_accent_preset', ''),
        'future_palette',
      );
      expect(
        SettingsStorage.allowedVarKeys(const []),
        contains('theme_accent_preset'),
      );
    },
  );

  test('home design is default for unknown persisted identifiers', () async {
    await SettingsStorage.setVar('home_design', 'future_design');
    final writes = <Object>[];
    SettingsStorage.saveObserver = writes.add;
    await notifier.load();
    expect(notifier.homeDesign.name, 'standard');
    expect(writes, isEmpty);
    expect(await SettingsStorage.getVar('home_design', ''), 'future_design');
    expect(SettingsStorage.allowedVarKeys(const []), contains('home_design'));
  });

  test(
    'new product design persists and is applied without changing palette',
    () async {
      await notifier.load();
      await notifier.setAppearanceMode(ExpressiveAppearance.amoled);
      await notifier.setAccentPalette(
        dynamicColor: false,
        preset: AccentPreset.ocean,
      );
      await notifier.setHomeDesign(HomeDesign.editorial);
      expect(notifier.homeDesign, HomeDesign.editorial);
      expect(
        notifier
            .standardThemeFor(Brightness.light)
            .extension<ClientDesign>()
            ?.design,
        HomeDesign.editorial,
      );
      expect(
        notifier
            .standardThemeFor(Brightness.dark, amoled: true)
            .extension<ClientDesign>()
            ?.design,
        HomeDesign.editorial,
      );
      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.homeDesign, HomeDesign.editorial);
      expect(notifier.signalHome, isFalse);
      expect(notifier.accentPreset, AccentPreset.ocean);
      expect(notifier.appearanceMode, ExpressiveAppearance.amoled);
      expect(await SettingsStorage.getVar('home_design', ''), 'editorial');
      await notifier.setSignalHome(true);
      expect(notifier.homeDesign, HomeDesign.signal);
    },
  );

  test(
    'legacy design preferences resolve without rewriting stored IDs',
    () async {
      const expected = <String, HomeDesign>{
        'standard': HomeDesign.standard,
        'signal': HomeDesign.signal,
        'editorial': HomeDesign.editorial,
        'compact': HomeDesign.editorial,
        'instrument': HomeDesign.instrument,
        'mosaic': HomeDesign.mosaic,
        'prism': HomeDesign.instrument,
        'obsidian': HomeDesign.mosaic,
        'future_design': HomeDesign.standard,
      };
      for (final (wire, choice) in expected.entries.map(
        (e) => (e.key, e.value),
      )) {
        SettingsStorage.saveObserver = null;
        await SettingsStorage.setVar('home_design', wire);
        SettingsStorage.resetCacheForTesting();
        final writes = <Object>[];
        SettingsStorage.saveObserver = writes.add;
        await notifier.load();
        expect(notifier.homeDesign, choice, reason: wire);
        expect(
          notifier
              .standardThemeFor(Brightness.light)
              .extension<ClientDesign>()
              ?.design,
          choice,
          reason: wire,
        );
        expect(writes, isEmpty, reason: wire);
        expect(await SettingsStorage.getVar('home_design', ''), wire);
        await notifier.setAppearanceMode(
          notifier.appearanceMode == ExpressiveAppearance.light
              ? ExpressiveAppearance.dark
              : ExpressiveAppearance.light,
        );
        expect(
          await SettingsStorage.getVar('home_design', ''),
          wire,
          reason:
              'Unrelated appearance changes must not rewrite old wire values',
        );
      }
      await notifier.setHomeDesign(HomeDesign.mosaic);
      expect(await SettingsStorage.getVar('home_design', ''), 'mosaic');
      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.homeDesign, HomeDesign.mosaic);
    },
  );

  test(
    'three new designs project actual app-wide material roles, not just an ID',
    () async {
      await notifier.load();
      // Use real dynamic accent data, then ensure design changes do not replace
      // it or the true-black surface. None of these properties depends on a tab.
      await notifier.setAccentPalette(
        dynamicColor: true,
        preset: AccentPreset.ocean,
      );
      for (final (brightness, amoled) in [
        (Brightness.light, false),
        (Brightness.dark, false),
        (Brightness.dark, true),
      ]) {
        await notifier.setHomeDesign(HomeDesign.standard);
        final standard = notifier.standardThemeFor(brightness, amoled: amoled);
        await notifier.setHomeDesign(HomeDesign.signal);
        final signal = notifier.standardThemeFor(brightness, amoled: amoled);
        expect(
          signal.copyWith(extensions: standard.extensions.values),
          standard,
        );
        final roles =
            <
              (
                ShapeBorder?,
                InputBorder?,
                ShapeBorder?,
                ShapeBorder?,
                TextStyle?,
              )
            >{};
        for (final design in [
          HomeDesign.editorial,
          HomeDesign.instrument,
          HomeDesign.mosaic,
        ]) {
          await notifier.setHomeDesign(design);
          final theme = notifier.standardThemeFor(brightness, amoled: amoled);
          expect(
            theme.colorScheme,
            standard.colorScheme,
            reason: '$design $brightness',
          );
          expect(
            theme.scaffoldBackgroundColor,
            standard.scaffoldBackgroundColor,
          );
          expect(
            theme.cardTheme.shape,
            isNot(standard.cardTheme.shape),
            reason: '$design card',
          );
          expect(
            theme.inputDecorationTheme.border,
            isNot(standard.inputDecorationTheme.border),
            reason: '$design input',
          );
          expect(
            theme.dialogTheme.shape,
            isNot(standard.dialogTheme.shape),
            reason: '$design dialog',
          );
          expect(
            theme.bottomSheetTheme.shape,
            isNot(standard.bottomSheetTheme.shape),
            reason: '$design sheet',
          );
          expect(
            theme.textTheme.titleLarge,
            isNot(standard.textTheme.titleLarge),
            reason: '$design typography',
          );
          expect(theme.listTileTheme.minTileHeight, greaterThanOrEqualTo(48));
          roles.add((
            theme.cardTheme.shape,
            theme.inputDecorationTheme.border,
            theme.dialogTheme.shape,
            theme.bottomSheetTheme.shape,
            theme.textTheme.titleLarge,
          ));
        }
        expect(
          roles,
          hasLength(3),
          reason: 'Shared visual systems must differ at the same palette',
        );
        if (amoled) expect(standard.colorScheme.surface, Colors.black);
      }
    },
  );

  test(
    'same canonical selection leaves alias intact and rapid changes keep latest design',
    () async {
      await SettingsStorage.setVar('home_design', 'prism');
      final writes = <Object>[];
      SettingsStorage.saveObserver = writes.add;
      await notifier.load();
      expect(notifier.homeDesign, HomeDesign.instrument);
      await notifier.setHomeDesign(HomeDesign.instrument);
      expect(writes, isEmpty);
      expect(await SettingsStorage.getVar('home_design', ''), 'prism');
      final first = notifier.setHomeDesign(HomeDesign.editorial);
      final palette = notifier.setAccentPalette(
        dynamicColor: false,
        preset: AccentPreset.iris,
      );
      final last = notifier.setHomeDesign(HomeDesign.mosaic);
      await Future.wait([first, palette, last]);
      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.homeDesign, HomeDesign.mosaic);
      expect(notifier.accentPreset, AccentPreset.iris);
      expect(await SettingsStorage.getVar('home_design', ''), 'mosaic');
    },
  );

  test(
    'queued design selection cannot leak across workspace generation',
    () async {
      await SettingsStorage.setVar('home_design', 'compact');
      final writes = <Object>[];
      SettingsStorage.saveObserver = writes.add;
      await notifier.load();
      expect(notifier.homeDesign, HomeDesign.editorial);
      final changing = notifier.setHomeDesign(HomeDesign.mosaic);
      SettingsStorage.nativePrefsGeneration.value++;
      await changing;
      await notifier.load();
      expect(notifier.homeDesign, HomeDesign.editorial);
      expect(await SettingsStorage.getVar('home_design', ''), 'compact');
      expect(writes, isEmpty);
      SettingsStorage.saveObserver = null;
      // The next workspace can still carry a different old identifier.
      await SettingsStorage.setVar('home_design', 'obsidian');
      SettingsStorage.nativePrefsGeneration.value++;
      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.homeDesign, HomeDesign.mosaic);
      expect(await SettingsStorage.getVar('home_design', ''), 'obsidian');
    },
  );

  test('Signal survives reload without changing mode or palette', () async {
    await notifier.load();
    expect(notifier.homeDesign.name, 'standard');
    await notifier.setAppearanceMode(ExpressiveAppearance.amoled);
    await notifier.setAccentPalette(
      dynamicColor: false,
      preset: AccentPreset.ocean,
    );
    await notifier.setSignalHome(true);
    expect(notifier.homeDesign.name, 'signal');
    await notifier.setAppearanceMode(ExpressiveAppearance.dark);
    SettingsStorage.resetCacheForTesting();
    await notifier.load();
    expect(notifier.homeDesign.name, 'signal');
    expect(notifier.appearanceMode, ExpressiveAppearance.dark);
    expect(notifier.accentPreset, AccentPreset.ocean);
    expect(await SettingsStorage.getVar('home_design', ''), 'signal');
    await notifier.setSignalHome(false);
    SettingsStorage.resetCacheForTesting();
    await notifier.load();
    expect(notifier.homeDesign.name, 'standard');
    expect(await SettingsStorage.getVar('home_design', ''), 'standard');
  });

  test('failed Signal write rolls back and does not lose palette', () async {
    await notifier.load();
    await notifier.setAccentPalette(
      dynamicColor: false,
      preset: AccentPreset.rose,
    );
    var saves = 0;
    SettingsStorage.saveObserver = (_) {
      if (++saves == 1) throw StateError('intentional save failure');
    };
    await expectLater(notifier.setSignalHome(true), throwsStateError);
    expect(notifier.homeDesign.name, 'standard');
    expect(notifier.accentPreset, AccentPreset.rose);
    SettingsStorage.resetCacheForTesting();
    await notifier.load();
    expect(notifier.homeDesign.name, 'standard');
    expect(notifier.accentPreset, AccentPreset.rose);
  });

  test(
    'rapid layout switches preserve the latest choice and other appearance',
    () async {
      await notifier.load();
      final first = notifier.setSignalHome(true);
      final palette = notifier.setAccentPalette(
        dynamicColor: false,
        preset: AccentPreset.iris,
      );
      final last = notifier.setSignalHome(false);
      expect(notifier.homeDesign.name, 'standard');
      await Future.wait([first, palette, last]);
      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.homeDesign.name, 'standard');
      expect(notifier.accentPreset, AccentPreset.iris);
    },
  );

  test('queued Signal tap cannot leak into a changed workspace', () async {
    await notifier.load();
    final writes = <Object>[];
    SettingsStorage.saveObserver = writes.add;
    final changing = notifier.setSignalHome(true);
    SettingsStorage.nativePrefsGeneration.value++;
    await changing;
    await notifier.load();
    expect(writes, isEmpty);
    expect(notifier.homeDesign.name, 'standard');
  });

  test(
    'manual accent, wallpaper and brightness persist ordered snapshots',
    () async {
      await notifier.load();
      final writes = <(String?, String?, String?, String?)>[];
      SettingsStorage.saveObserver = (settings) => writes.add((
        (settings['native_prefs'] as Map?)?['app_theme_mode'] as String?,
        (settings['vars'] as Map?)?['amoled_dark'] as String?,
        (settings['vars'] as Map?)?['dynamic_color'] as String?,
        (settings['vars'] as Map?)?['theme_accent_preset'] as String?,
      ));

      final pending = [
        notifier.setAccentPalette(
          dynamicColor: false,
          preset: AccentPreset.ocean,
        ),
        notifier.setAppearanceMode(ExpressiveAppearance.amoled),
        notifier.setAccentPalette(
          dynamicColor: true,
          preset: AccentPreset.ocean,
        ),
        notifier.setAccentPalette(
          dynamicColor: false,
          preset: AccentPreset.rose,
        ),
      ];
      expect(notifier.accentPreset, AccentPreset.rose);
      expect(notifier.seed, AccentPreset.rose.seed);
      expect(notifier.dynamicColor, isFalse);
      expect(notifier.appearanceMode, ExpressiveAppearance.amoled);

      await Future.wait(pending);
      expect(writes, [
        (null, null, 'false', 'ocean'),
        ('dark', 'true', 'false', 'ocean'),
        ('dark', 'true', 'true', 'ocean'),
        ('dark', 'true', 'false', 'rose'),
      ]);

      SettingsStorage.resetCacheForTesting();
      await notifier.load();
      expect(notifier.accentPreset, AccentPreset.rose);
      expect(notifier.appearanceMode, ExpressiveAppearance.amoled);
      expect(notifier.dynamicColor, isFalse);
    },
  );

  test(
    'unreadable complete palette is not offered without a valid accent',
    () async {
      final raw = androidTonalPaletteFixture(wallpaper);
      raw['accent1']!['100'] = raw['accent1']!['40']!;
      platformAccent = null;
      messenger.setMockMethodCallHandler(utils, (call) async {
        if (call.method == 'systemAccentColor') return platformAccent;
        if (call.method == 'systemTonalPalettes') return raw;
        return null;
      });
      await SettingsStorage.setVar('theme_accent_preset', 'iris');
      await SettingsStorage.setDynamicColor(true);
      await notifier.load();
      expect(notifier.dynamicColorAvailable, isFalse);
      expect(notifier.dynamicColor, isTrue);
      expect(notifier.palettes, isNull);
      expect(notifier.seed, AccentPreset.iris.seed);

      platformAccent = wallpaper.toARGB32();
      await notifier.load();
      expect(notifier.dynamicColorAvailable, isTrue);
      expect(notifier.palettes, isNull);
      expect(notifier.seed, wallpaper);
    },
  );

  test(
    'wallpaper loss retains remembered fallback without rewriting',
    () async {
      await SettingsStorage.setVar('theme_accent_preset', 'iris');
      await SettingsStorage.setDynamicColor(true);
      platformAccent = null;
      final writes = <Object>[];
      SettingsStorage.saveObserver = writes.add;
      await notifier.load();
      expect(notifier.dynamicColorAvailable, isFalse);
      expect(notifier.dynamicColor, isTrue);
      expect(notifier.accentPreset, AccentPreset.iris);
      expect(notifier.seed, AccentPreset.iris.seed);

      final preview = notifier.previewTheme(
        appearance: ExpressiveAppearance.dark,
        dynamicColor: true,
        accentPreset: AccentPreset.iris,
        platformBrightness: Brightness.light,
      );
      final actual = expressiveTheme(
        brightness: Brightness.dark,
        seed: notifier.seed,
        palettes: notifier.palettes,
      );
      expect(preview.colorScheme, actual.colorScheme);
      expect(writes, isEmpty);

      await notifier.setAccentPalette(
        dynamicColor: false,
        preset: AccentPreset.iris,
      );
      expect(notifier.dynamicColor, isFalse);
      expect(await SettingsStorage.getDynamicColor(), isFalse);
    },
  );

  test('failed palette write restores raw keys and optimistic UI', () async {
    await notifier.load();
    var saves = 0;
    SettingsStorage.saveObserver = (_) {
      if (++saves == 1) throw StateError('intentional save failure');
    };
    final change = notifier.setAccentPalette(
      dynamicColor: false,
      preset: AccentPreset.forest,
    );
    expect(notifier.accentPreset, AccentPreset.forest);
    await expectLater(change, throwsStateError);
    expect(notifier.accentPreset, AccentPreset.copper);
    expect(notifier.dynamicColor, isFalse);
    expect(
      await SettingsStorage.getVar('theme_accent_preset', 'missing'),
      'missing',
    );

    await notifier.setAccentPalette(
      dynamicColor: false,
      preset: AccentPreset.slate,
    );
    SettingsStorage.resetCacheForTesting();
    expect(await SettingsStorage.getVar('theme_accent_preset', ''), 'slate');
  });

  test(
    'failed older palette write cannot undo a later successful choice',
    () async {
      await notifier.load();
      var saves = 0;
      SettingsStorage.saveObserver = (_) {
        if (++saves == 1) throw StateError('intentional save failure');
      };
      final first = notifier.setAccentPalette(
        dynamicColor: false,
        preset: AccentPreset.forest,
      );
      final failure = expectLater(first, throwsStateError);
      final second = notifier.setAccentPalette(
        dynamicColor: false,
        preset: AccentPreset.rose,
      );
      await failure;
      await second;
      expect(notifier.accentPreset, AccentPreset.rose);
      SettingsStorage.resetCacheForTesting();
      expect(await SettingsStorage.getVar('theme_accent_preset', ''), 'rose');
    },
  );

  test(
    'explicit draft commits new palette once; preview is read only',
    () async {
      await notifier.load();
      final writes = <Object>[];
      SettingsStorage.saveObserver = writes.add;
      final preview = notifier.previewTheme(
        appearance: ExpressiveAppearance.amoled,
        dynamicColor: false,
        accentPreset: AccentPreset.ocean,
        platformBrightness: Brightness.light,
      );
      expect(preview.colorScheme.surface, Colors.black);
      expect(writes, isEmpty);
      expect(notifier.accentPreset, AccentPreset.copper);

      final finish = notifier.applyAppearanceDraft(
        appearance: ExpressiveAppearance.amoled,
        dynamicColor: false,
        accentPreset: AccentPreset.ocean,
      );
      expect(notifier.accentPreset, AccentPreset.copper);
      await finish;
      expect(writes, hasLength(1));
      expect(notifier.accentPreset, AccentPreset.ocean);
      expect(notifier.appearanceMode, ExpressiveAppearance.amoled);
      expect(await SettingsStorage.getVar('theme_accent_preset', ''), 'ocean');
      expect(await SettingsStorage.getVar('amoled_dark', ''), 'true');
      expect(await SettingsStorage.getNativeThemeMode(), 'dark');
      expect(
        preview.colorScheme,
        expressiveTheme(
          brightness: Brightness.dark,
          amoled: true,
          seed: notifier.seed,
          palettes: notifier.palettes,
        ).colorScheme,
      );
    },
  );

  test(
    'a settings tap following a draft changes only its intended field',
    () async {
      await notifier.load();
      final finish = notifier.applyAppearanceDraft(
        appearance: ExpressiveAppearance.amoled,
        dynamicColor: false,
        accentPreset: AccentPreset.ocean,
      );
      final latest = notifier.setAppearanceMode(ExpressiveAppearance.light);
      await Future.wait([finish, latest]);
      expect(notifier.appearanceMode, ExpressiveAppearance.light);
      expect(notifier.accentPreset, AccentPreset.ocean);
      SettingsStorage.resetCacheForTesting();
      expect(await SettingsStorage.getNativeThemeMode(), 'light');
      expect(await SettingsStorage.getVar('theme_accent_preset', ''), 'ocean');
    },
  );

  test('queued draft rejects a changed workspace without writing', () async {
    await notifier.load();
    final writes = <Object>[];
    SettingsStorage.saveObserver = writes.add;
    final finish = notifier.applyAppearanceDraft(
      appearance: ExpressiveAppearance.dark,
      dynamicColor: true,
      accentPreset: AccentPreset.iris,
    );
    final failure = expectLater(finish, throwsStateError);
    SettingsStorage.nativePrefsGeneration.value++;
    await failure;
    await notifier.load();
    expect(writes, isEmpty);
    expect(notifier.accentPreset, AccentPreset.copper);
    expect(notifier.appearanceMode, ExpressiveAppearance.system);
  });

  test(
    'slow wallpaper refresh does not block a newer manual selection',
    () async {
      await notifier.load();
      final refresh = Completer<int?>();
      final started = Completer<void>();
      messenger.setMockMethodCallHandler(utils, (call) async {
        if (call.method != 'systemAccentColor') return null;
        started.complete();
        return refresh.future;
      });
      final first = notifier.setAccentPalette(
        dynamicColor: true,
        preset: AccentPreset.copper,
      );
      await started.future;
      final manual = notifier.setAccentPalette(
        dynamicColor: false,
        preset: AccentPreset.forest,
      );
      await manual.timeout(const Duration(seconds: 3));
      expect(notifier.seed, AccentPreset.forest.seed);
      refresh.complete(0xFFB33870);
      await first;
      expect(notifier.seed, AccentPreset.forest.seed);
      expect(await SettingsStorage.getDynamicColor(), isFalse);
    },
  );

  test(
    'older asynchronous wallpaper refresh cannot replace newer color',
    () async {
      await SettingsStorage.setDynamicColor(true);
      await notifier.load();
      final older = Completer<int?>();
      final started = Completer<void>();
      var calls = 0;
      const latest = Color(0xFF234A92);
      messenger.setMockMethodCallHandler(utils, (call) async {
        if (call.method != 'systemAccentColor') return null;
        if (++calls == 1) {
          started.complete();
          return older.future;
        }
        return latest.toARGB32();
      });
      final first = notifier.load();
      await started.future;
      await notifier.load();
      expect(notifier.seed, latest);
      older.complete(0xFFB33870);
      await first;
      expect(notifier.seed, latest);
    },
  );
}
