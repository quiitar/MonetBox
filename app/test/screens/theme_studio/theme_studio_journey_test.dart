import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_preview.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_screen.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_services.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/ui/theme/theme_profile_resolver.dart';
import 'package:lxbox/ui/theme/theme_feedback_scope.dart';
import '../../services/theme_studio/theme_feedback_dispatcher_cases.dart'
    show Harness, feedback, tick, pulse;
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _key(String name) => find.byKey(ValueKey(name));

class _Community implements StudioCommunityActions {
  int indexRequests = 0, previewRequests = 0, themeRequests = 0;
  bool failIndex = false;
  final item = const StudioCommunityEntry(
    handle: 'entry',
    id: 'harbor-glass',
    name: 'Harbor Glass',
    author: 'MonetBox',
    license: 'MIT',
    profileVersion: 1,
  );
  @override
  Future<StudioCommunitySnapshot> browse() async {
    indexRequests++;
    if (failIndex) {
      throw const StudioCommunityException(StudioCommunityFailure.network);
    }
    return StudioCommunitySnapshot(
      handle: 'snapshot',
      revision: 'abc123',
      schemaVersion: 1,
      isPreview: true,
      entries: [item],
    );
  }

  @override
  Future<ImageProvider> fetchPreview(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry entry,
  ) async {
    expect(snapshot.handle, 'snapshot');
    expect(entry, same(item));
    previewRequests++;
    return MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLttAAAAABJRU5ErkJggg==',
      ),
    );
  }

  @override
  Future<ThemeProfile> fetchTheme(
    StudioCommunitySnapshot snapshot,
    StudioCommunityEntry entry,
  ) async {
    expect(snapshot.handle, 'snapshot');
    expect(entry, same(item));
    themeRequests++;
    return _profile(item.name);
  }
}

class _WallpaperPicker implements StudioPortableActions {
  _WallpaperPicker(this.background);
  final ThemeBackground background;

  @override
  Future<ThemeBackground?> pickBackground() async => background;

  @override
  Future<ThemeProfile?> importProfile() async => null;

  @override
  Future<StudioExportReceipt> exportProfile(
    ThemeProfile profile,
    StudioExportTarget target,
  ) async => StudioExportReceipt.cancelled;
}

ThemeProfile _profile(String name) => ThemeProfile(
  name: name,
  appearance: ThemeAppearance.legacy,
  light: ThemeVariant(source: ThemeColorSource.seed, seed: 0x486b82),
  dark: ThemeVariant(source: ThemeColorSource.seed, seed: 0x7b5c43),
);

class _FakeServices implements ThemeStudioServices {
  final records = <StudioProfileRef, ThemeProfile>{};
  StudioProfileRef? active;
  int saves = 0;
  int applies = 0;
  int clears = 0;
  int duplicates = 0;
  bool stale = false;
  bool failSave = false;
  bool activeUnavailable = false;
  bool cardOpacityLimited = false;
  bool forcePreviewWarnings = false;
  ThemeProfile? previewed;
  StudioVariant? previewMode;
  StudioPortableActions? actions;
  StudioCommunityActions? catalog;
  @override
  StudioPortableActions? get portable => actions;
  @override
  StudioCommunityActions? get community => catalog;
  @override
  StudioFeedbackActions? get feedback => null;

  StudioSession get session => StudioSession(
    lease: this,
    activeRef: active,
    appliedRef: activeUnavailable ? null : active,
  );

  @override
  Future<StudioLibrary> loadLibrary() async => StudioLibrary(
    session: session,
    profiles: [
      for (final entry in records.entries)
        StudioProfileSummary(ref: entry.key, name: entry.value.name),
    ],
    activeProfile: activeUnavailable ? null : records[active],
    activeUnavailable: activeUnavailable,
  );

  @override
  ThemeProfile createDraft({required bool fromCurrent, required String name}) =>
      (fromCurrent ? records[active] : null)?.copyWith(name: name) ??
      _profile(name);

  @override
  Future<ThemeProfile> loadProfile(StudioProfileRef ref) async => records[ref]!;

  @override
  Future<StudioProfileRef> saveProfile(
    ThemeProfile profile, {
    StudioProfileRef? expected,
  }) async {
    if (failSave) throw StateError('fixture failure');
    saves++;
    final ref = StudioProfileRef(
      profileId: expected?.profileId ?? 'id-$saves',
      revisionSha256: 'revision-$saves',
    );
    if (expected != null) records.remove(expected);
    records[ref] = profile;
    return ref;
  }

  @override
  Future<StudioProfileRef> duplicateProfile(StudioProfileRef ref, String name) {
    duplicates++;
    return saveProfile(records[ref]!.copyWith(name: name));
  }

  @override
  Future<StudioMutation> applyProfile(
    StudioProfileRef ref,
    StudioSession scope,
  ) async {
    if (stale || scope.activeRef != active) {
      return const StudioMutation(StudioMutationStatus.workspaceChanged);
    }
    applies++;
    active = ref;
    activeUnavailable = false;
    return StudioMutation(StudioMutationStatus.done, session: session);
  }

  @override
  Future<StudioMutation> clearProfile(StudioSession scope) async {
    if (stale || scope.activeRef != active) {
      return const StudioMutation(StudioMutationStatus.workspaceChanged);
    }
    clears++;
    active = null;
    activeUnavailable = false;
    return StudioMutation(StudioMutationStatus.done, session: session);
  }

  @override
  Future<StudioMutation> archiveProfile(
    StudioProfileRef ref,
    StudioSession scope,
  ) async {
    if (stale || scope.activeRef != active) {
      return const StudioMutation(StudioMutationStatus.workspaceChanged);
    }
    records.remove(ref);
    if (active == ref) active = null;
    return StudioMutation(StudioMutationStatus.done, session: session);
  }

  @override
  bool canSaveProfile(ThemeProfile profile) => true;

  @override
  StudioPreview preview(ThemeProfile profile, StudioVariant variant) {
    previewed = profile;
    previewMode = variant;
    final resolved = resolveThemeProfile(
      profile,
      brightness: variant.brightness,
      amoled: variant.isAmoled,
    );
    return StudioPreview(
      theme: expressiveTheme(
        brightness: variant.brightness,
        amoled: variant.isAmoled,
        resolved: resolved,
      ),
      deviceFallback: forcePreviewWarnings || resolved.devicePaletteUnavailable,
      wallpaperSuppressed: forcePreviewWarnings,
      cardOpacityLimited: cardOpacityLimited,
    );
  }
}

Future<void> _idle(WidgetTester tester) async {
  await tester.pumpAndSettle(
    const Duration(milliseconds: 16),
    EnginePhase.sendSemanticsUpdate,
    const Duration(seconds: 3),
  );
  expect(tester.takeException(), isNull);
  expect(tester.binding.hasScheduledFrame, isFalse);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = _key(key);
  if (finder.evaluate().isEmpty) {
    final inspector = find.descendant(
      of: _key('studio-inspector'),
      matching: find.byType(Scrollable),
    );
    final library = find.descendant(
      of: _key('studio-library'),
      matching: find.byType(Scrollable),
    );
    final scrollable = inspector.evaluate().isNotEmpty ? inspector : library;
    if (scrollable.evaluate().isNotEmpty) {
      final scroll = tester.state<ScrollableState>(scrollable.first);
      scroll.position.jumpTo(0);
      await _idle(tester);
      if (finder.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          finder,
          200,
          maxScrolls: 28,
          scrollable: scrollable.first,
        );
      }
    }
  }
  expect(finder, findsOneWidget, reason: key);
  await tester.ensureVisible(finder);
  await _idle(tester);
  expect(finder.hitTestable(), findsOneWidget, reason: key);
  await tester.tap(finder);
  await _idle(tester);
}

Future<void> _open(
  WidgetTester tester,
  _FakeServices services, {
  Size size = const Size(400, 840),
  double scale = 1,
  bool reduced = false,
  TextDirection direction = TextDirection.ltr,
  String locale = 'en',
  Brightness brightness = Brightness.light,
  bool amoled = false,
  Widget Function(Widget)? wrap,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  final app = RepaintBoundary(
    key: const ValueKey('studio-capture'),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: Locale(locale),
      supportedLocales: LocaleController.supportedLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: expressiveTheme(brightness: brightness, amoled: amoled),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(scale),
        ),
        child: Directionality(textDirection: direction, child: child!),
      ),
      home: ThemeStudioScreen(services: services),
    ),
  );
  await tester.pumpWidget(wrap?.call(app) ?? app);
  await _idle(tester);
}

Future<void> _create(WidgetTester tester) async {
  await _tap(tester, 'studio-create');
  await _tap(tester, 'studio-create-current');
  expect(_key('studio-editor'), findsOneWidget);
}

void main() {
  testWidgets(
    'phone keeps sections and preview reachable deep in the inspector',
    (tester) async {
      final services = _FakeServices();
      await _open(
        tester,
        services,
        size: const Size(320, 704),
        scale: 1.7,
        reduced: true,
        brightness: Brightness.dark,
        amoled: true,
      );
      await _create(tester);
      expect(services.previewMode, StudioVariant.amoled);
      await _tap(tester, 'studio-section-picker');
      await _tap(tester, 'studio-section-shapes');
      await _tap(tester, 'studio-component-hero-cookieLobes-increase');
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: _key('studio-inspector'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final offset = scroll.position.pixels;
      expect(offset, greaterThan(0));
      expect(_key('studio-section-picker').hitTestable(), findsOneWidget);
      expect(_key('studio-preview').hitTestable(), findsOneWidget);
      await tester.tap(_key('studio-preview'));
      await _idle(tester);
      await _tap(tester, 'studio-variant-light');
      expect(services.previewMode, StudioVariant.light);
      await tester.pageBack();
      await _idle(tester);
      expect(scroll.position.pixels, closeTo(offset, 1));
      expect(services.applies, 0);
      await tester.tap(_key('studio-preview'));
      await _idle(tester);
      expect(services.previewMode, StudioVariant.amoled);
    },
  );

  testWidgets('leaving can save without applying and a failed save stays put', (
    tester,
  ) async {
    final services = _FakeServices()..failSave = true;
    await _open(tester, services, size: const Size(320, 704), scale: 1.7);
    await _create(tester);
    await tester.pageBack();
    await _idle(tester);
    await _tap(tester, 'studio-exit-save');
    expect(_key('studio-editor'), findsOneWidget);
    expect(services.records, isEmpty);
    expect(services.applies, 0);
    services.failSave = false;
    await tester.pageBack();
    await _idle(tester);
    await _tap(tester, 'studio-exit-save');
    expect(_key('studio-library'), findsOneWidget);
    expect(_key('studio-editor'), findsNothing);
    expect(services.saves, 1);
    expect(services.applies, 0);
  });

  testWidgets(
    'dock choices name the Station design without changing stored modes',
    (tester) async {
      final services = _FakeServices();
      await _open(tester, services, reduced: true);
      await _create(tester);
      await _tap(tester, 'studio-group-shapes');
      final normal = _key('studio-dock-mattePill');
      final compact = _key('studio-dock-compactIndicator');
      await tester.ensureVisible(normal);
      await _idle(tester);
      expect(
        find.descendant(of: normal, matching: find.text('Station')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: compact, matching: find.text('Compact station')),
        findsOneWidget,
      );
      await _tap(tester, 'studio-dock-compactIndicator');
      expect(services.previewed!.appearance.dock, ThemeDock.compactIndicator);
      await _tap(tester, 'studio-dock-mattePill');
      expect(services.previewed!.appearance.dock, ThemeDock.mattePill);
    },
  );

  testWidgets('one slider drag is one undo and one redo', (tester) async {
    final services = _FakeServices();
    await _open(tester, services, reduced: true);
    await _create(tester);
    await _tap(tester, 'studio-group-shapes');
    await _tap(tester, 'studio-shape-soft');
    final slider = _key('studio-corner-radius');
    await tester.ensureVisible(slider);
    await _idle(tester);
    final rect = tester.getRect(slider);
    final drag = await tester.startGesture(
      Offset(rect.left + rect.width * .72, rect.center.dy),
    );
    for (var i = 0; i < 10; i++) {
      await drag.moveBy(Offset(-rect.width * .04, 0));
      await tester.pump();
    }
    await drag.up();
    await _idle(tester);
    final finalRadius = services.previewed!.appearance.cornerRadiusDp;
    expect(finalRadius, isNot(28));
    await _tap(tester, 'studio-undo');
    expect(services.previewed!.appearance.cornerRadiusDp, 28);
    expect(services.previewed!.appearance.shapeFamily, ThemeShapeFamily.soft);
    await _tap(tester, 'studio-undo');
    expect(
      services.previewed!.appearance.shapeFamily,
      ThemeShapeFamily.expressive,
    );
    await _tap(tester, 'studio-redo');
    await _tap(tester, 'studio-redo');
    expect(services.previewed!.appearance.cornerRadiusDp, finalRadius);
  });

  testWidgets('dragging back to inherited value does not pin an override', (
    tester,
  ) async {
    final services = _FakeServices();
    await _open(tester, services, reduced: true);
    await _create(tester);
    await _tap(tester, 'studio-group-shapes');
    await _tap(tester, 'studio-shape-soft');
    await _tap(tester, 'studio-undo');
    final slider = _key('studio-component-hero-cookieLobes');
    tester.widget<Slider>(slider).onChangeStart!(8);
    tester.widget<Slider>(slider).onChanged!(9);
    await _idle(tester);
    tester.widget<Slider>(slider).onChanged!(8);
    await _idle(tester);
    tester.widget<Slider>(slider).onChangeEnd!(8);
    await _idle(tester);
    expect(services.previewed!.personalization.components, isEmpty);
    await _tap(tester, 'studio-redo');
    expect(services.previewed!.appearance.shapeFamily, ThemeShapeFamily.soft);
    expect(services.previewed!.personalization.components, isEmpty);
  });

  testWidgets('short Russian preview fits with all diagnostic notes present', (
    tester,
  ) async {
    await tester.runAsync(() => LocaleController.I.bootstrap('ru'));
    addTearDown(LocaleController.I.resetForTesting);
    final services = _FakeServices()
      ..forcePreviewWarnings = true
      ..cardOpacityLimited = true;
    await _open(
      tester,
      services,
      size: const Size(320, 520),
      scale: 1.7,
      reduced: true,
      locale: 'ru',
    );
    await _create(tester);
    await _tap(tester, 'studio-preview');
    expect(_key('studio-preview-surface'), findsOneWidget);
    await _tap(tester, 'studio-preview-notes');
    expect(_key('studio-preview-card-opacity-warning'), findsOneWidget);
    await _tap(tester, 'studio-preview-notes-close');
    await _idle(tester);
    expect(_key('studio-preview-surface'), findsOneWidget);
    expect(services.applies, 0);
  });

  testWidgets('picked wallpaper can be made visible without another editor', (
    tester,
  ) async {
    final fixture = ThemeProfile.fromJson(
      jsonDecode(
            File(
              'test/fixtures/theme_studio/harbor-glass-background.monettheme',
            ).readAsStringSync(),
          )
          as Map<String, Object?>,
    );
    final services = _FakeServices()
      ..actions = _WallpaperPicker(fixture.light.background!);
    await _open(tester, services, reduced: true);
    await _create(tester);
    await _tap(tester, 'studio-background-pick');
    expect(services.previewed!.light.background, isNotNull);
    expect(services.previewed!.appearance.backdropOpacityPermille, 0);
    await _tap(tester, 'studio-background-show');
    expect(
      services.previewed!.appearance.backdropOpacityPermille,
      greaterThan(0),
    );
    expect(services.applies, 0);
    await _tap(tester, 'studio-undo');
    expect(services.previewed!.appearance.backdropOpacityPermille, 0);
    expect(services.previewed!.light.background, isNotNull);
  });

  testWidgets('draft is not active until separate saved Apply', (tester) async {
    final services = _FakeServices();
    await _open(tester, services);
    await _create(tester);
    expect(services.saves, 0);
    expect(services.applies, 0);
    expect(_key('studio-apply'), findsNothing);
    await _tap(tester, 'studio-group-shapes');
    await _tap(tester, 'studio-shape-soft');
    expect(services.previewed!.appearance.shapeFamily, ThemeShapeFamily.soft);
    expect(services.applies, 0);
    await _tap(tester, 'studio-undo');
    expect(
      services.previewed!.appearance.shapeFamily,
      ThemeShapeFamily.expressive,
    );
    await _tap(tester, 'studio-redo');
    expect(services.previewed!.appearance.shapeFamily, ThemeShapeFamily.soft);
    await _tap(tester, 'studio-save');
    expect(services.saves, 1);
    expect(
      services.records.values.single.appearance.shapeFamily,
      ThemeShapeFamily.soft,
    );
    expect(services.active, isNull);
    expect(services.applies, 0);
    await _tap(tester, 'studio-apply');
    expect(services.applies, 1);
    expect(services.active, services.records.keys.single);
    expect(tester.takeException(), isNull);
  });

  testWidgets('v2 label and component remain draft-only until Save', (
    tester,
  ) async {
    final services = _FakeServices();
    await _open(tester, services);
    await _create(tester);
    await _tap(tester, 'studio-group-type');
    expect(find.text('Preview uses the app language.'), findsNothing);
    // The global asset cache also serves later locale-bootstrap tests.
    // Do not leave its first Chinese load tied to this fake-async zone.
    await tester.runAsync(
      () => rootBundle.loadString('assets/l10n/zh/ui.json'),
    );
    await _tap(tester, 'studio-label-locale-zh');
    expect(find.text('Preview uses the app language.'), findsOneWidget);
    await _tap(tester, 'studio-label-locale-en');
    expect(find.text('Preview uses the app language.'), findsNothing);
    await _tap(tester, 'studio-label-navHome');
    await tester.enterText(_key('studio-label-input'), 'My space');
    await _idle(tester);
    await _tap(tester, 'studio-label-confirm');
    expect(
      services.previewed!.personalization.labelOverride(
        ThemeLabelId.navHome,
        ThemeLabelLocale.en,
      ),
      'My space',
    );
    expect(services.previewed!.wireSchemaVersion, 2);
    await _tap(tester, 'studio-preview');
    expect(find.text('My space'), findsOneWidget);
    await tester.pageBack();
    await _idle(tester);
    expect(services.saves, 0);
    expect(services.applies, 0);
    await _tap(tester, 'studio-group-shapes');
    await _tap(tester, 'studio-component-hero-cookieLobes-increase');
    expect(
      services
          .previewed!
          .personalization
          .components[ThemeComponentId.hero]!
          .cookieLobes,
      9,
    );
    await _tap(tester, 'studio-save');
    expect(services.saves, 1);
    expect(services.records.values.single.wireSchemaVersion, 2);
    expect(services.active, isNull);
  });

  testWidgets(
    'community retries preserve pinned results and review does not install',
    (tester) async {
      final catalog = _Community();
      final services = _FakeServices()..catalog = catalog;
      await _open(tester, services);
      expect(catalog.indexRequests, 0);
      await _tap(tester, 'studio-community');
      expect(catalog.indexRequests, 0);
      await _tap(tester, 'studio-community-refresh');
      expect(catalog.indexRequests, 1);
      expect(catalog.previewRequests, 0);
      expect(catalog.themeRequests, 0);
      catalog.failIndex = true;
      await _tap(tester, 'studio-community-refresh');
      expect(catalog.indexRequests, 2);
      await _tap(tester, 'studio-community-item-harbor-glass');
      expect(catalog.themeRequests, 0);
      await _tap(tester, 'studio-community-review');
      expect(catalog.themeRequests, 1);
      expect(_key('studio-editor'), findsOneWidget);
      expect(services.previewed!.name, catalog.item.name);
      expect(services.saves, 0);
      expect(services.applies, 0);
    },
  );

  testWidgets('failed save and stale workspace never apply a draft', (
    tester,
  ) async {
    final services = _FakeServices()..failSave = true;
    await _open(tester, services);
    await _create(tester);
    await _tap(tester, 'studio-save');
    expect(services.records, isEmpty);
    expect(_key('studio-apply'), findsNothing);
    services.failSave = false;
    await _tap(tester, 'studio-save');
    services.stale = true;
    await _tap(tester, 'studio-apply');
    expect(services.applies, 0);
    expect(services.active, isNull);
    expect(
      find.text('Workspace changed. Reopen Theme Studio.'),
      findsOneWidget,
    );
  });

  testWidgets('preview switches actual modes and tabs without saving', (
    tester,
  ) async {
    final services = _FakeServices();
    await _open(
      tester,
      services,
      size: const Size(320, 640),
      scale: 1.7,
      reduced: true,
      direction: TextDirection.rtl,
    );
    await _create(tester);
    await _tap(tester, 'studio-preview');
    await _tap(tester, 'studio-variant-amoled');
    expect(services.previewMode, StudioVariant.amoled);
    final surface = Theme.of(
      tester.element(_key('studio-preview-surface')),
    ).colorScheme.surface;
    expect(surface, Colors.black);
    await _tap(tester, 'home-tab-1');
    expect(_key('studio-preview-servers'), findsOneWidget);
    await _tap(tester, 'home-tab-2');
    expect(_key('studio-preview-routes'), findsOneWidget);
    await _tap(tester, 'home-tab-3');
    expect(_key('studio-preview-settings'), findsOneWidget);
    expect(services.saves, 0);
    expect(services.applies, 0);
    expect(tester.takeException(), isNull);
  });
  testWidgets('preview explicitly reports the contrast opacity safeguard', (
    tester,
  ) async {
    final services = _FakeServices()..cardOpacityLimited = true;
    await _open(tester, services, size: const Size(1040, 900));
    await _create(tester);
    expect(_key('studio-card-opacity-warning'), findsOneWidget);
    expect(_key('studio-preview-card-opacity-warning'), findsOneWidget);
    expect(services.applies, 0);
  });

  testWidgets('selected but unavailable does not claim applied status', (
    tester,
  ) async {
    const ref = StudioProfileRef(profileId: 'stale', revisionSha256: 'one');
    final services = _FakeServices()
      ..records[ref] = _profile('Unavailable test')
      ..active = ref
      ..activeUnavailable = true;
    await _open(tester, services);
    expect(find.text('Standard appearance'), findsOneWidget);
    expect(find.text('Applied'), findsNothing);
    expect(find.text('Older revision applied'), findsNothing);
    expect(find.text('Selected revision unavailable'), findsOneWidget);
    final selectionRetry = _key('studio-profile-menu-stale');
    await tester.ensureVisible(selectionRetry);
    await _tap(tester, 'studio-profile-menu-stale');
    expect(find.text('Retry applying').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Retry applying'));
    await _idle(tester);
    expect(services.applies, 1);
    expect(find.text('Applied'), findsOneWidget);
    expect(find.text('Selected revision unavailable'), findsNothing);
  });

  testWidgets(
    'actual specimen reflects card, source, snack and motion tokens',
    (tester) async {
      final services = _FakeServices();
      final profile = _profile('Token proof').copyWith(
        personalization: ThemePersonalization(
          components: {
            ThemeComponentId.sourceCard: ThemeComponentCustomization(
              paddingDp: 20,
              gapDp: 11,
            ),
            ThemeComponentId.card: ThemeComponentCustomization(gapDp: 13),
            ThemeComponentId.snack: ThemeComponentCustomization(
              paddingDp: 18,
              gapDp: 15,
            ),
          },
          motion: {
            ThemeMotionGroup.reorder: ThemeMotionCustomization(
              spatialStyle: ThemeSpatialStyle.settle,
            ),
            ThemeMotionGroup.expand: ThemeMotionCustomization(enabled: false),
          },
        ),
      );
      var page = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, update) => StudioSpecimen(
              profile: profile,
              preview: services.preview(profile, StudioVariant.light),
              page: page,
              onPageChanged: (next) => update(() => page = next),
              motionStage: ThemeMotionGroup.reorder,
            ),
          ),
        ),
      );
      await _idle(tester);
      expect(
        tester.widget<Padding>(_key('studio-demo-source-padding')).padding,
        const EdgeInsets.all(20),
      );
      expect(tester.getSize(_key('studio-demo-source-gap')).height, 11);
      await _tap(tester, 'studio-motion-replay');
      final tween = tester.widget<TweenAnimationBuilder<double>>(
        find
            .descendant(
              of: _key('studio-demo-node-1'),
              matching: find.byType(TweenAnimationBuilder<double>),
            )
            .first,
      );
      expect(tween.curve, isNot(same(ExpressiveMotion.spatialCurve)));
      await _tap(tester, 'home-tab-3');
      final expand = _key('studio-demo-expand-chevron');
      expect(tester.widget<AnimatedRotation>(expand).duration, Duration.zero);
      final card = _key('studio-demo-card');
      final cardTheme = Theme.of(tester.element(card)).cardTheme;
      expect(cardTheme.margin, const EdgeInsets.all(13));
      await _tap(tester, 'studio-demo-snack');
      final toast = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(toast.padding, const EdgeInsets.all(18));
      expect(toast.margin, const EdgeInsets.all(15));
      expect(
        find.text('Preview notification. No settings changed.'),
        findsOneWidget,
      );
      expect(services.applies, 0);
      // Let the finite toast timeout settle before disposing the harness.
      await tester.pump(const Duration(seconds: 5));
      await _idle(tester);
    },
  );

  for (final (language, studio, edit, home) in [
    ('ru', 'Студия тем', 'Тема', 'Главная'),
    ('zh', '主题工作室', '主题', '首页'),
  ]) {
    testWidgets('$language stays localized at 320 dp and 1.7×', (tester) async {
      await tester.runAsync(() => LocaleController.I.bootstrap(language));
      addTearDown(LocaleController.I.resetForTesting);
      if (language == 'ru') await _loadCaptureFont(tester);
      final services = _FakeServices();
      await _open(
        tester,
        services,
        size: const Size(320, 704),
        scale: 1.7,
        reduced: true,
        locale: language,
      );
      expect(find.text(studio), findsOneWidget);
      void expectSafeList(Finder list, double contentBottomPadding) {
        expect(MediaQuery.paddingOf(tester.element(list)).bottom, 0);
        expect(
          tester
              .widget<ListView>(list)
              .padding!
              .resolve(TextDirection.ltr)
              .bottom,
          contentBottomPadding,
        );
        expect(tester.getRect(list).bottom, lessThanOrEqualTo(704 - 24));
        expect(tester.takeException(), isNull);
      }

      expectSafeList(
        find.descendant(
          of: _key('studio-library'),
          matching: find.byType(ListView),
        ),
        24,
      );
      await _create(tester);
      expect(find.text(edit), findsOneWidget);
      expectSafeList(_key('studio-inspector'), 16);
      await _tap(tester, 'studio-name');
      tester.view.viewInsets = const FakeViewPadding(bottom: 280);
      await _idle(tester);
      await tester.enterText(
        _key('studio-name-input'),
        language == 'ru' ? 'Лесной свет' : '林间光',
      );
      await _idle(tester);
      await _tap(tester, 'studio-name-confirm');
      tester.view.resetViewInsets();
      await _idle(tester);
      expect(
        find.text(language == 'ru' ? 'Лесной свет' : '林间光'),
        findsOneWidget,
      );
      await _tap(tester, 'studio-preview');
      expect(find.text(home), findsWidgets);
      if (language == 'ru') await _capture(tester, '05-studio-compact-ru');
      await _tap(tester, 'home-tab-1');
      expect(_key('studio-preview-servers'), findsOneWidget);
      expect(services.applies, 0);
    });
  }

  testWidgets(
    'approved Studio input uses accepted typed cues; specimen stays quiet',
    (tester) async {
      final services = _FakeServices();
      final h = Harness();
      h.configure(feedback(ThemeFeedbackCue(sound: tick, haptic: pulse)));
      await _open(
        tester,
        services,
        wrap: (child) => ThemeFeedbackScope(
          dispatcher: h.dispatcher,
          refresh: (_) => h.clock.advance(1000),
          child: child,
        ),
      );
      expect(h.driver.calls, isEmpty);
      await _create(tester);
      await _tap(tester, 'studio-group-shapes');
      await _tap(tester, 'studio-shape-soft');
      await _tap(tester, 'studio-undo');
      await _tap(tester, 'studio-redo');
      await _tap(tester, 'studio-preview');
      final before = h.driver.calls.length;
      await _tap(tester, 'studio-demo-connect');
      await tester.pump(const Duration(seconds: 1));
      await _idle(tester);
      expect(h.driver.calls.length, before);
      await tester.pageBack();
      await _idle(tester);
      await _tap(tester, 'studio-save');
      await _tap(tester, 'studio-apply');
      final actions = h.driver.calls.map((call) => call.action).toList();
      for (final expected in [
        ThemeFeedbackAction.studioCreate,
        ThemeFeedbackAction.studioEditField,
        ThemeFeedbackAction.studioUndo,
        ThemeFeedbackAction.studioRedo,
        ThemeFeedbackAction.studioPreview,
        ThemeFeedbackAction.studioSave,
        ThemeFeedbackAction.studioApply,
      ]) {
        expect(
          actions.where((action) => action == expected).length,
          1,
          reason: expected.wireName,
        );
      }
      expect(services.applies, 1);
    },
  );

  testWidgets(
    'wide editor owns exactly one live preview and replays VPN states',
    (tester) async {
      await _loadCaptureFont(tester);
      final services = _FakeServices();
      await _open(tester, services, size: const Size(1040, 900));
      await _capture(tester, '01-studio-library');
      await _create(tester);
      expect(_key('studio-preview-surface'), findsOneWidget);
      expect(_key('home-floating-dock'), findsOneWidget);
      expect(_key('studio-preview'), findsNothing);
      await _capture(tester, '02-studio-wide-inspector');
      await _tap(tester, 'studio-group-motion');
      await _tap(tester, 'studio-try-motion');
      expect(_key('studio-motion-replay'), findsOneWidget);
      expect(find.text('Disconnected'), findsOneWidget);
      await _capture(tester, '03-studio-motion-replay');
      await tester.tap(_key('studio-motion-replay'));
      await tester.pump();
      expect(find.text('Connecting…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 950));
      await _idle(tester);
      expect(find.text('Connected'), findsOneWidget);
      await _capture(tester, '04-studio-connected');
      await tester.tap(_key('studio-motion-replay'));
      await tester.pump();
      expect(find.text('Stopping…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 950));
      await _idle(tester);
      expect(find.text('Disconnected'), findsOneWidget);
      expect(services.applies, 0);
      expect(services.saves, 0);
    },
  );
}

Future<void> _loadCaptureFont(WidgetTester tester) async {
  if (Platform.environment['MONETBOX_STUDIO_CAPTURE'] == null) return;
  await tester.runAsync(() async {
    final font = FontLoader('Onest');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Onest-$weight.ttf'));
    }
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
}

Future<void> _capture(WidgetTester tester, String name) async {
  final dir = Platform.environment['MONETBOX_STUDIO_CAPTURE'];
  if (dir == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    _key('studio-capture'),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.5);
    try {
      final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      await Directory(dir).create(recursive: true);
      await File('$dir/$name.png').writeAsBytes(png.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}
