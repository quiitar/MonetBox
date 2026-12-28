import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_screen.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_services.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

ThemeProfile _theme(String name) => ThemeProfile(
  name: name,
  appearance: ThemeAppearance.legacy,
  light: ThemeVariant(source: ThemeColorSource.seed, seed: 0x486b82),
  dark: ThemeVariant(source: ThemeColorSource.seed, seed: 0x7b5c43),
);

class _Catalog implements StudioCommunityActions {
  late final snapshot = StudioCommunitySnapshot(
    handle: Object(),
    revision: 'abc123',
    schemaVersion: 1,
    isPreview: true,
    entries: List.generate(
      14,
      (i) => StudioCommunityEntry(
        handle: Object(),
        id: 'theme-$i',
        name: 'Harbor Glass $i',
        author: 'MonetBox',
        license: 'AGPL-3.0',
        profileVersion: 1,
      ),
    ),
  );
  int browseCalls = 0, imageCalls = 0, themeCalls = 0;
  bool failBrowse = false, failImage = false, failTheme = false;
  Completer<ThemeProfile>? pendingTheme;

  @override
  Future<StudioCommunitySnapshot> browse() async {
    browseCalls++;
    if (failBrowse) {
      throw const StudioCommunityException(StudioCommunityFailure.network);
    }
    return snapshot;
  }

  void _verifyPinned(
    StudioCommunitySnapshot pinned,
    StudioCommunityEntry item,
  ) {
    expect(pinned, same(snapshot));
    expect(snapshot.entries, contains(same(item)));
  }

  @override
  Future<ImageProvider> fetchPreview(
    StudioCommunitySnapshot pinned,
    StudioCommunityEntry item,
  ) async {
    _verifyPinned(pinned, item);
    imageCalls++;
    if (failImage) {
      throw const StudioCommunityException(StudioCommunityFailure.network);
    }
    return MemoryImage(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVQIHWP4z8DwHwAFgAI/ScLttAAAAABJRU5ErkJggg==',
      ),
    );
  }

  @override
  Future<ThemeProfile> fetchTheme(
    StudioCommunitySnapshot pinned,
    StudioCommunityEntry item,
  ) async {
    _verifyPinned(pinned, item);
    themeCalls++;
    if (failTheme) {
      throw const StudioCommunityException(StudioCommunityFailure.integrity);
    }
    if (pendingTheme case final pending?) return pending.future;
    return _theme(item.name);
  }
}

class _Services implements ThemeStudioServices {
  _Services(this.community);
  @override
  final _Catalog community;
  @override
  StudioPortableActions? get portable => null;
  @override
  StudioFeedbackActions? get feedback => null;
  int saves = 0, applies = 0, libraryLoads = 0;
  bool failLibraryLoad = false;
  Completer<void>? pendingLibraryLoad;

  @override
  Future<StudioLibrary> loadLibrary() async {
    libraryLoads++;
    if (pendingLibraryLoad case final pending?) await pending.future;
    if (failLibraryLoad) throw StateError('library unavailable');
    return StudioLibrary(
      session: StudioSession(lease: this, activeRef: null),
      profiles: const [],
    );
  }

  @override
  ThemeProfile createDraft({required bool fromCurrent, required String name}) =>
      _theme(name);

  @override
  bool canSaveProfile(ThemeProfile profile) => true;

  @override
  StudioPreview preview(ThemeProfile profile, StudioVariant variant) =>
      StudioPreview(
        theme: expressiveTheme(
          brightness: variant.brightness,
          amoled: variant.isAmoled,
        ),
      );

  @override
  Future<StudioProfileRef> saveProfile(
    ThemeProfile profile, {
    StudioProfileRef? expected,
  }) async {
    saves++;
    return const StudioProfileRef(profileId: 'saved', revisionSha256: 'one');
  }

  @override
  Future<StudioMutation> applyProfile(
    StudioProfileRef ref,
    StudioSession session,
  ) async {
    applies++;
    return StudioMutation(StudioMutationStatus.done, session: session);
  }

  @override
  Future<ThemeProfile> loadProfile(StudioProfileRef ref) =>
      throw StateError('unexpected load');
  @override
  Future<StudioProfileRef> duplicateProfile(
    StudioProfileRef ref,
    String name,
  ) => throw StateError('unexpected duplicate');
  @override
  Future<StudioMutation> clearProfile(StudioSession session) =>
      throw StateError('unexpected clear');
  @override
  Future<StudioMutation> archiveProfile(
    StudioProfileRef ref,
    StudioSession session,
  ) => throw StateError('unexpected archive');
}

Future<void> _open(WidgetTester tester, _Services services) async {
  tester.view.physicalSize = const Size(320, 704);
  tester.view.devicePixelRatio = 1;
  tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: expressiveTheme(brightness: Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.7),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: ThemeStudioScreen(services: services),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, 'studio-community');
}

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = _key(key);
  if (finder.evaluate().isEmpty) {
    final scrollable = find.byType(Scrollable).first;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        160,
        maxScrolls: 20,
        scrollable: scrollable,
      );
    }
  }
  expect(finder, findsOneWidget, reason: key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget, reason: key);
  await tester.tap(finder);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

ScrollableState _listScroll(WidgetTester tester) =>
    tester.state<ScrollableState>(
      find
          .descendant(
            of: _key('studio-community-screen'),
            matching: find.byType(Scrollable),
          )
          .first,
    );

void main() {
  testWidgets(
    'catalog discovery has no implicit downloads and retains its exact scroll on return from editor',
    (tester) async {
      final catalog = _Catalog();
      final services = _Services(catalog);
      await _open(tester, services);
      expect(catalog.browseCalls, 0);
      expect(catalog.imageCalls, 0);
      expect(catalog.themeCalls, 0);

      await _tap(tester, 'studio-community-refresh');
      expect(catalog.browseCalls, 1);
      expect(catalog.imageCalls, 0);
      expect(catalog.themeCalls, 0);

      final list = _listScroll(tester);
      final target = _key('studio-community-item-theme-11');
      await tester.scrollUntilVisible(
        target,
        260,
        scrollable: find.byWidget(list.widget),
      );
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      final offset = list.position.pixels;
      expect(offset, greaterThan(0));
      expect(target.hitTestable(), findsOneWidget);
      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(catalog.themeCalls, 0);
      expect(catalog.imageCalls, 0);

      await _tap(tester, 'studio-community-review');
      expect(_key('studio-editor'), findsOneWidget);
      expect(catalog.themeCalls, 1);
      expect(catalog.imageCalls, 0);
      expect(services.saves, 0);
      expect(services.applies, 0);

      await tester.pageBack();
      await tester.pumpAndSettle();
      // An untouched imported draft may leave directly; if protected by the
      // dirty-draft prompt, explicitly discard only that unsaved draft.
      if (find.text('Discard').evaluate().isNotEmpty) {
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
      }
      expect(
        _key('studio-community-review'),
        findsOneWidget,
        reason: 'Back from the editor must return to the same catalog detail',
      );
      expect(_key('studio-community-detail'), findsOneWidget);
      final detailScroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: _key('studio-community-detail'),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      detailScroll.position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(find.text('Harbor Glass 11'), findsOneWidget);
      // The exact verified candidate can be tried again offline without a
      // second unprompted request or a stale catalog refresh.
      await _tap(tester, 'studio-community-review');
      expect(catalog.themeCalls, 1);
      expect(_key('studio-editor'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      if (find.text('Discard').evaluate().isNotEmpty) {
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
      }
      expect(_key('studio-community-detail'), findsOneWidget);
      expect(services.saves, 0);
      expect(services.applies, 0);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(_key('studio-community-screen'), findsOneWidget);
      expect(_listScroll(tester).position.pixels, closeTo(offset, 2));
      expect(catalog.browseCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'picture and editable theme are separate explicit actions, with retry for each',
    (tester) async {
      final catalog = _Catalog();
      final services = _Services(catalog);
      await _open(tester, services);
      await _tap(tester, 'studio-community-refresh');
      catalog.failBrowse = true;
      await _tap(tester, 'studio-community-refresh');
      expect(find.text('Showing the last verified catalog.'), findsOneWidget);
      await _tap(tester, 'studio-community-item-theme-0');
      expect(find.text('Try in studio'), findsOneWidget);
      expect(find.text('Show preview picture'), findsOneWidget);
      expect(
        _key('studio-community-preview-image').hitTestable(),
        findsOneWidget,
      );

      catalog.failImage = true;
      await _tap(tester, 'studio-community-preview-image');
      expect(find.text('Could not reach the theme catalog.'), findsOneWidget);
      expect(catalog.imageCalls, 1);
      expect(catalog.themeCalls, 0);

      catalog.failImage = false;
      await _tap(tester, 'studio-community-preview-image');
      expect(catalog.imageCalls, 2);
      expect(catalog.themeCalls, 0);
      expect(find.byType(Image), findsOneWidget);

      catalog.failTheme = true;
      await _tap(tester, 'studio-community-review');
      expect(
        find.text('This theme did not pass verification.'),
        findsOneWidget,
      );
      expect(_key('studio-editor'), findsNothing);
      expect(catalog.themeCalls, 1);

      catalog.failTheme = false;
      await _tap(tester, 'studio-community-review');
      expect(_key('studio-editor'), findsOneWidget);
      expect(catalog.themeCalls, 2);
      expect(services.saves, 0);
      expect(services.applies, 0);
    },
  );

  testWidgets(
    'leaving during verification cannot open an editor after cancellation',
    (tester) async {
      final catalog = _Catalog();
      final services = _Services(catalog);
      await _open(tester, services);
      await _tap(tester, 'studio-community-refresh');
      await _tap(tester, 'studio-community-item-theme-0');
      final pending = catalog.pendingTheme = Completer<ThemeProfile>();
      final review = _key('studio-community-review');
      if (review.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          review,
          160,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(review);
      await tester.pumpAndSettle();
      await tester.tap(review);
      await tester.pump();
      expect(catalog.themeCalls, 1);

      await tester.pageBack();
      // Complete while the pop is settling; "mounted" alone is insufficient.
      pending.complete(_theme('Harbor Glass 0'));
      await tester.pumpAndSettle();
      expect(_key('studio-community-screen'), findsOneWidget);
      expect(_key('studio-editor'), findsNothing);
      expect(services.saves, 0);
      expect(services.applies, 0);
    },
  );
  testWidgets(
    'leaving during library recovery cannot reopen the verified theme',
    (tester) async {
      final catalog = _Catalog();
      final services = _Services(catalog);
      await _open(tester, services);
      await _tap(tester, 'studio-community-refresh');
      await _tap(tester, 'studio-community-item-theme-0');
      await _tap(tester, 'studio-community-review');
      expect(_key('studio-editor'), findsOneWidget);
      expect(services.libraryLoads, 1);

      // Returning from the first review normally refreshes the theme library.
      // Make that refresh fail, so Try again has to recover the workspace
      // before opening a new editor route.
      services.failLibraryLoad = true;
      await tester.pageBack();
      await tester.pumpAndSettle();
      if (find.text('Discard').evaluate().isNotEmpty) {
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
      }
      expect(_key('studio-community-detail'), findsOneWidget);
      expect(services.libraryLoads, 2);

      services.failLibraryLoad = false;
      final recover = services.pendingLibraryLoad = Completer<void>();
      final review = _key('studio-community-review');
      await tester.ensureVisible(review);
      await tester.pumpAndSettle();
      await tester.tap(review);
      await tester.pump();
      expect(catalog.themeCalls, 1, reason: 'candidate is already verified');
      expect(services.libraryLoads, 3, reason: 'library retry is in flight');
      await tester.pageBack();
      recover.complete();
      await tester.pumpAndSettle();

      expect(_key('studio-community-screen'), findsOneWidget);
      expect(_key('studio-editor'), findsNothing);
      expect(services.saves, 0);
      expect(services.applies, 0);
    },
  );
}
