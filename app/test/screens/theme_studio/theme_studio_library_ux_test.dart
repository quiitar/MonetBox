import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_editor.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_screen.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_services.dart';
import 'package:lxbox/ui/theme/theme_profile_resolver.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

Finder _key(String name) => find.byKey(ValueKey(name));

ThemeProfile _theme(String name) => ThemeProfile(
  name: name,
  appearance: ThemeAppearance.legacy,
  light: ThemeVariant(source: ThemeColorSource.seed, seed: 0x486b82),
  dark: ThemeVariant(source: ThemeColorSource.seed, seed: 0x7b5c43),
);

class _Fixture implements ThemeStudioServices, StudioPortableActions {
  final saved = <StudioProfileRef, ThemeProfile>{};
  StudioProfileRef? applied;
  ThemeProfile? current;
  bool failLoad = false;
  int loads = 0, imports = 0, saves = 0, applies = 0;

  @override
  StudioPortableActions get portable => this;
  @override
  StudioCommunityActions? get community => null;
  @override
  StudioFeedbackActions? get feedback => null;

  StudioSession get session =>
      StudioSession(lease: this, activeRef: applied, appliedRef: applied);

  @override
  Future<StudioLibrary> loadLibrary() async {
    loads++;
    if (failLoad) throw StateError('read failed');
    return StudioLibrary(
      session: session,
      profiles: [
        for (final entry in saved.entries)
          StudioProfileSummary(ref: entry.key, name: entry.value.name),
      ],
      activeProfile: current,
    );
  }

  @override
  ThemeProfile createDraft({required bool fromCurrent, required String name}) =>
      (fromCurrent ? current : null)?.copyWith(name: name) ?? _theme(name);

  @override
  Future<ThemeProfile> loadProfile(StudioProfileRef ref) async => saved[ref]!;

  @override
  Future<StudioProfileRef> saveProfile(
    ThemeProfile profile, {
    StudioProfileRef? expected,
  }) async {
    saves++;
    return const StudioProfileRef(profileId: 'new', revisionSha256: 'saved');
  }

  @override
  Future<StudioProfileRef> duplicateProfile(
    StudioProfileRef ref,
    String name,
  ) => throw UnimplementedError();

  @override
  Future<StudioMutation> applyProfile(
    StudioProfileRef ref,
    StudioSession prior,
  ) async {
    applies++;
    expect(prior.activeRef, applied);
    applied = ref;
    current = saved[ref];
    return StudioMutation(StudioMutationStatus.done, session: session);
  }

  @override
  Future<StudioMutation> clearProfile(StudioSession session) =>
      throw UnimplementedError();

  @override
  Future<StudioMutation> archiveProfile(
    StudioProfileRef ref,
    StudioSession session,
  ) => throw UnimplementedError();

  @override
  bool canSaveProfile(ThemeProfile profile) => true;

  @override
  StudioPreview preview(ThemeProfile profile, StudioVariant variant) =>
      StudioPreview(
        theme: expressiveTheme(
          brightness: variant.brightness,
          amoled: variant.isAmoled,
          resolved: resolveThemeProfile(
            profile,
            brightness: variant.brightness,
            amoled: variant.isAmoled,
          ),
        ),
      );

  @override
  Future<ThemeProfile?> importProfile() async {
    imports++;
    return _theme('Imported safely');
  }

  @override
  Future<ThemeBackground?> pickBackground() => throw UnimplementedError();

  @override
  Future<StudioExportReceipt> exportProfile(
    ThemeProfile profile,
    StudioExportTarget target,
  ) => throw UnimplementedError();
}

Future<void> _open(WidgetTester tester, _Fixture service) async {
  tester.view.physicalSize = const Size(320, 704);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: true, textScaler: TextScaler.linear(1.7)),
        child: child!,
      ),
      home: ThemeStudioScreen(services: service),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = _key(key);
  final library = find.descendant(
    of: _key('studio-library'),
    matching: find.byType(Scrollable),
  );
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 180, scrollable: library.first);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget, reason: key);
  await tester.tap(finder);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  const latest = StudioProfileRef(profileId: 'ocean', revisionSha256: 'latest');
  const older = StudioProfileRef(profileId: 'ocean', revisionSha256: 'older');

  testWidgets('start customizing current appearance without a setup detour', (
    tester,
  ) async {
    final service = _Fixture();
    await _open(tester, service);
    expect(_key('studio-customize-current').hitTestable(), findsOneWidget);
    await _tap(tester, 'studio-customize-current');
    final editor = tester.widget<ThemeStudioEditorScreen>(
      find.byType(ThemeStudioEditorScreen),
    );
    expect(editor.ref, isNull);
    expect(service.saves, 0);
    expect(service.applies, 0);
    expect(service.imports, 0);
  });

  testWidgets('customize the exact current saved revision in place', (
    tester,
  ) async {
    final service = _Fixture()
      ..saved[latest] = _theme('Ocean')
      ..current = _theme('Ocean')
      ..applied = latest;
    await _open(tester, service);
    await _tap(tester, 'studio-customize-current');
    final editor = tester.widget<ThemeStudioEditorScreen>(
      find.byType(ThemeStudioEditorScreen),
    );
    expect(editor.ref, latest);
    expect(editor.initial, service.current);
    expect(service.saves, 0);
    expect(service.applies, 0);
  });

  testWidgets('older applied revision starts a separate editable copy', (
    tester,
  ) async {
    final service = _Fixture()
      ..saved[latest] = _theme('Ocean edited')
      ..current = _theme('Ocean')
      ..applied = older;
    await _open(tester, service);
    await _tap(tester, 'studio-customize-current');
    final editor = tester.widget<ThemeStudioEditorScreen>(
      find.byType(ThemeStudioEditorScreen),
    );
    expect(editor.ref, isNull);
    expect(editor.initial.light, service.current!.light);
    expect(service.saves, 0);
    expect(service.applies, 0);
  });

  testWidgets('a saved theme can be applied directly; import remains review', (
    tester,
  ) async {
    final service = _Fixture()..saved[latest] = _theme('Ocean');
    await _open(tester, service);
    expect(service.imports, 0);
    await _tap(tester, 'studio-profile-apply-ocean');
    expect(service.applied, latest);
    expect(service.applies, 1);
    expect(service.saves, 0);
    await _tap(tester, 'studio-import-text');
    final editor = tester.widget<ThemeStudioEditorScreen>(
      find.byType(ThemeStudioEditorScreen),
    );
    expect(editor.initial.name, 'Imported safely');
    expect(editor.ref, isNull);
    expect(service.imports, 1);
    expect(service.applies, 1);
    expect(service.saves, 0);
  });

  testWidgets('refresh failure keeps the list, blocks operations and retries', (
    tester,
  ) async {
    final service = _Fixture()
      ..saved[latest] = _theme('Ocean')
      ..current = _theme('Ocean')
      ..applied = latest;
    await _open(tester, service);
    await _tap(tester, 'studio-profile-ocean');
    service.failLoad = true;
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(_key('studio-library-refresh-error'), findsOneWidget);
    expect(find.text('Ocean'), findsWidgets);
    // The pinned importer and cached profile itself are both blocked. Read
    // the old row through the scrollable library, then return to Retry.
    expect(
      tester.widget<ExpressiveIconButton>(_key('studio-import')).onPressed,
      isNull,
    );
    final scroll = find.descendant(
      of: _key('studio-library'),
      matching: find.byType(Scrollable),
    );
    final row = _key('studio-profile-ocean');
    if (row.evaluate().isEmpty) {
      await tester.scrollUntilVisible(row, 180, scrollable: scroll.first);
    }
    expect(tester.widget<ExpressivePressable>(row).onTap, isNull);
    tester.state<ScrollableState>(scroll.first).position.jumpTo(0);
    await tester.pumpAndSettle();
    service.failLoad = false;
    await _tap(tester, 'studio-library-retry');
    expect(_key('studio-library-refresh-error'), findsNothing);
    expect(
      tester.widget<ExpressiveIconButton>(_key('studio-import')).onPressed,
      isNotNull,
    );
    expect(service.loads, 3);
    expect(service.applies, 0);
    expect(service.saves, 0);
  });
}
