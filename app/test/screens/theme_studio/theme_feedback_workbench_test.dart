import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/screens/theme_studio/theme_feedback_workbench.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_feedback_binding.dart';
import 'package:lxbox/screens/theme_studio/theme_feedback_review_screen.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_feedback_stock_clips.dart';
import 'package:lxbox/services/l10n/locale_controller.dart';
import 'package:lxbox/screens/theme_studio/theme_studio_services.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

Finder key(String name) => find.byKey(ValueKey(name));

class _FeedbackIo implements StudioFeedbackActions {
  int previews = 0, imports = 0, auditions = 0, stops = 0, prepares = 0;
  ThemeFeedbackCue? lastCue;
  Completer<StudioFeedbackAuditionResult>? pending;
  StudioFeedbackAuditionResult? nextOutcome;
  ThemeFeedbackClip? clip;
  ThemeProfile? active;
  bool approved = false, sound = true, haptic = true;
  int approvals = 0, disables = 0, masters = 0;
  bool rejectReview = false;
  @override
  Future<StudioFeedbackLocalStatus> loadLocalStatus() async =>
      StudioFeedbackLocalStatus(
        soundEnabled: sound,
        hapticEnabled: haptic,
        approved: approved,
      );
  @override
  void beginPreview(Object token) {
    previews++;
  }

  @override
  void preparePreview(Object token, ThemeFeedback feedback) {
    prepares++;
  }

  @override
  void endPreview(Object token) {
    stops++;
  }

  @override
  void cancelPreview(Object token) {
    stops++;
  }

  @override
  Future<ThemeFeedbackClip?> pickSound() async {
    imports++;
    return clip;
  }

  @override
  Future<StudioFeedbackAuditionResult> audition(
    Object token,
    ThemeFeedbackCue cue,
    ThemeFeedback feedback,
  ) async {
    auditions++;
    lastCue = cue;
    if (pending case final waiter?) return waiter.future;
    if (nextOutcome case final outcome?) {
      nextOutcome = null;
      return outcome;
    }
    return StudioFeedbackAuditionResult(
      sound: cue.sound == null
          ? StudioFeedbackChannel.notRequested
          : StudioFeedbackChannel.played,
      haptic: cue.haptic == null
          ? StudioFeedbackChannel.notRequested
          : StudioFeedbackChannel.played,
    );
  }

  @override
  Future<StudioFeedbackReview?> reviewActive(StudioSession session) async =>
      active == null
      ? null
      : StudioFeedbackReview(
          handle: this,
          profile: active!,
          session: session,
          local: await loadLocalStatus(),
        );
  @override
  Future<StudioSession> enableFeedback(StudioFeedbackReview review) async {
    if (rejectReview) throw StateError('stale fixture');
    approvals++;
    approved = true;
    return review.session;
  }

  @override
  Future<StudioSession> disableFeedback(StudioSession session) async {
    disables++;
    approved = false;
    return session;
  }

  @override
  Future<StudioSession> setFeedbackMasters(
    StudioSession session, {
    bool? soundEnabled,
    bool? hapticEnabled,
  }) async {
    masters++;
    sound = soundEnabled ?? sound;
    haptic = hapticEnabled ?? haptic;
    return session;
  }
}

Future<void> tap(WidgetTester tester, String name) async {
  final finder = key(name);
  if (finder.evaluate().isEmpty) {
    final scroll = find.descendant(
      of: key('feedback-inspector').evaluate().isNotEmpty
          ? key('feedback-inspector')
          : key('feedback-action-list'),
      matching: find.byType(Scrollable),
    );
    if (scroll.evaluate().isNotEmpty) {
      await tester.scrollUntilVisible(
        finder,
        180,
        scrollable: scroll.first,
        maxScrolls: 24,
      );
    }
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  expect(finder.hitTestable(), findsOneWidget, reason: name);
  await tester.tap(finder);
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

const _captureKey = ValueKey('feedback-capture-root');
Future<void> _captureFonts(WidgetTester tester) async {
  if (Platform.environment['MONETBOX_STUDIO_FEEDBACK_CAPTURE'] == null) return;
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
  final dir = Platform.environment['MONETBOX_STUDIO_FEEDBACK_CAPTURE'];
  if (dir == null) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_captureKey),
  );
  await tester.runAsync(() async {
    final picture = await boundary.toImage(pixelRatio: 1.5);
    try {
      final png = (await picture.toByteData(format: ui.ImageByteFormat.png))!;
      await Directory(dir).create(recursive: true);
      await File('$dir/$name.png').writeAsBytes(png.buffer.asUint8List());
    } finally {
      picture.dispose();
    }
  });
}

void main() {
  testWidgets(
    'search starts across all categories, recovers and retains position',
    (tester) async {
      tester.view.physicalSize = const Size(390, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final io = _FeedbackIo();
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: ThemeFeedbackWorkbench(
            initial: ThemeFeedback.empty,
            actions: io,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(key('feedback-search').hitTestable(), findsOneWidget);
      expect(
        tester.widget<StudioChoicePill>(key('feedback-group-all')).selected,
        isTrue,
      );
      await tester.enterText(key('feedback-search'), 'subscription');
      await tester.pumpAndSettle();
      await tap(tester, 'feedback-action-sourceReorder');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(key('feedback-search')).controller!.text,
        'subscription',
      );
      expect(
        key('feedback-action-sourceReorder').hitTestable(),
        findsOneWidget,
      );
      await tap(tester, 'feedback-clear-search');
      expect(
        tester.widget<TextField>(key('feedback-search')).controller!.text,
        isEmpty,
      );
      await Scrollable.ensureVisible(
        tester.element(key('feedback-group-home')),
        alignment: 0.1,
      );
      await tester.pumpAndSettle();
      final scroll = tester
          .widget<ListView>(key('feedback-inspector'))
          .controller!;
      final chipOffset = scroll.offset;
      expect(chipOffset, greaterThan(0));
      await tester.tap(key('feedback-group-home'));
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(chipOffset, 1));
      expect(key('feedback-group-home').hitTestable(), findsOneWidget);
      await tester.ensureVisible(key('feedback-category-defaults'));
      expect(key('feedback-category-defaults').hitTestable(), findsOneWidget);
      await tester.ensureVisible(key('feedback-search'));
      await tester.enterText(key('feedback-search'), 'HWID');
      await tester.pumpAndSettle();
      await tap(tester, 'feedback-search-all');
      await tap(tester, 'feedback-action-deviceCopyHwid');
      expect(io.auditions, 0);
    },
  );

  testWidgets(
    'sound and vibration can be explicitly tried beside their controls',
    (tester) async {
      final io = _FeedbackIo();
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: ThemeFeedbackWorkbench(
            initial: ThemeFeedback.empty,
            actions: io,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'feedback-defaults');
      await tap(tester, 'feedback-sound-builtIn');
      expect(
        tester.getTopLeft(key('feedback-play-sound')).dy,
        greaterThan(tester.getTopLeft(key('feedback-sound-builtIn')).dy),
      );
      await tap(tester, 'feedback-haptic-preset');
      expect(
        tester.getTopLeft(key('feedback-vibrate')).dy,
        greaterThan(tester.getTopLeft(key('feedback-haptic-preset')).dy),
      );
      expect(io.auditions, 0);
      await tap(tester, 'feedback-play-sound');
      expect(io.lastCue?.sound?.mode, ThemeFeedbackSoundMode.builtIn);
      expect(io.lastCue?.haptic, isNull);
      await tap(tester, 'feedback-vibrate');
      expect(io.lastCue?.sound, isNull);
      expect(io.lastCue?.haptic?.mode, ThemeFeedbackHapticMode.preset);
      await tap(tester, 'feedback-try-both');
      expect(io.lastCue?.sound?.mode, ThemeFeedbackSoundMode.builtIn);
      expect(io.lastCue?.haptic?.mode, ThemeFeedbackHapticMode.preset);
      expect(io.auditions, 3);
    },
  );

  testWidgets('draft axes edit, undo and explicit audition are independent', (
    tester,
  ) async {
    final io = _FeedbackIo();
    ThemeFeedback? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              key: const ValueKey('open'),
              onPressed: () async {
                saved = await Navigator.of(context).push<ThemeFeedback>(
                  MaterialPageRoute(
                    builder: (_) => ThemeFeedbackWorkbench(
                      initial: ThemeFeedback.empty,
                      actions: io,
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tap(tester, 'open');
    expect(io.auditions, 0);
    await tap(tester, 'feedback-action-homeConnect');
    await tap(tester, 'feedback-sound-builtIn');
    expect(io.auditions, 0);
    await tap(tester, 'feedback-haptic-off');
    await tap(tester, 'feedback-undo');
    await tap(tester, 'feedback-redo');
    await tap(tester, 'feedback-play-sound');
    expect(io.auditions, 1);
    expect(io.lastCue?.sound?.mode, ThemeFeedbackSoundMode.builtIn);
    expect(io.lastCue?.haptic, isNull);
    await tap(tester, 'feedback-done');
    expect(
      saved?.actions[ThemeFeedbackAction.homeConnect]?.sound?.mode,
      ThemeFeedbackSoundMode.builtIn,
    );
    expect(
      saved?.actions[ThemeFeedbackAction.homeConnect]?.haptic?.mode,
      ThemeFeedbackHapticMode.off,
    );
    expect(io.auditions, 1);
    expect(io.stops, greaterThan(0));
  });
  testWidgets('import only stages a clip and selecting it is still silent', (
    tester,
  ) async {
    final io = _FeedbackIo();
    io.clip = await tester.runAsync(
      () => PortableThemeCodec.decodeSound(
        ThemeFeedbackStockClips.bytes(ThemeFeedbackEarcon.tick),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        home: ThemeFeedbackWorkbench(initial: ThemeFeedback.empty, actions: io),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'feedback-defaults');
    await tap(tester, 'feedback-import-clip');
    expect(io.imports, 1);
    expect(io.auditions, 0);
    expect(
      tester.widget<StudioChoicePill>(key('feedback-sound-inherit')).selected,
      isTrue,
    );
    await tap(tester, 'feedback-clip-0');
    expect(
      tester.widget<StudioChoicePill>(key('feedback-sound-clip')).selected,
      isTrue,
    );
    expect(io.auditions, 0);
    await tap(tester, 'feedback-play-sound');
    expect(io.lastCue?.sound?.sha256, io.clip?.sha256);
    expect(io.auditions, 1);
  });

  for (final language in ['ru', 'zh']) {
    testWidgets('$language 320dp / 1.7× bounded pattern editor', (
      tester,
    ) async {
      await tester.runAsync(() => LocaleController.I.bootstrap(language));
      addTearDown(LocaleController.I.resetForTesting);
      tester.view.physicalSize = const Size(320, 704);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 28);
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 28);
      addTearDown(tester.view.reset);
      if (language == 'ru') await _captureFonts(tester);
      final io = _FeedbackIo();
      await tester.pumpWidget(
        RepaintBoundary(
          key: _captureKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            locale: Locale(language),
            supportedLocales: LocaleController.supportedLocales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            theme: expressiveTheme(brightness: Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(1.7),
                disableAnimations: true,
              ),
              child: Directionality(
                textDirection: language == 'ru'
                    ? TextDirection.ltr
                    : TextDirection.rtl,
                child: child!,
              ),
            ),
            home: ThemeFeedbackWorkbench(
              initial: ThemeFeedback.empty,
              actions: io,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(getLocalText.s('Sound and vibration')), findsOneWidget);
      void expectSafeInspector() {
        final list = key('feedback-inspector');
        expect(MediaQuery.paddingOf(tester.element(list)).bottom, 0);
        expect(
          tester
              .widget<ListView>(list)
              .padding!
              .resolve(TextDirection.ltr)
              .bottom,
          20,
          reason: 'Outer SafeArea already consumed the navigation inset',
        );
        expect(tester.getRect(list).bottom, lessThanOrEqualTo(704 - 28));
        expect(
          tester.getRect(key('feedback-done')).bottom,
          lessThanOrEqualTo(704 - 28),
        );
        expect(tester.takeException(), isNull);
      }

      expectSafeInspector();
      if (language == 'ru') {
        await _capture(tester, '03-feedback-compact-presets-ru');
      }
      // The pinned search must remain usable with a real-size keyboard inset.
      await tester.showKeyboard(key('feedback-search'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 270);
      await tester.enterText(key('feedback-search'), 'HWID');
      await tester.pumpAndSettle();
      expect(key('feedback-clear-search').hitTestable(), findsOneWidget);
      expect(key('feedback-done'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(key('feedback-clear-search'));
      FocusManager.instance.primaryFocus?.unfocus();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(key('feedback-done').hitTestable(), findsOneWidget);
      expect(io.auditions, 0);
      await tap(tester, 'feedback-defaults');
      expectSafeInspector();
      await tap(tester, 'feedback-haptic-pattern');
      await tap(tester, 'feedback-add-pulse');
      await tap(tester, 'feedback-add-pulse');
      expect(
        tester.widget<OutlinedButton>(key('feedback-add-pulse')).onPressed,
        isNull,
      );
      await tap(tester, 'feedback-vibrate');
      expect(io.lastCue?.sound, isNull);
      expect(io.lastCue?.haptic?.pulses.length, 3);
      expect(io.auditions, 1);
      if (language == 'ru') {
        await tester.ensureVisible(key('feedback-waveform'));
        await tester.pumpAndSettle();
        await _capture(tester, '04-feedback-compact-vibration-ru');
      }
    });
  }

  testWidgets('a changed draft cancels both pending and accepted playback', (
    tester,
  ) async {
    final io = _FeedbackIo();
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        home: ThemeFeedbackWorkbench(initial: ThemeFeedback.empty, actions: io),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'feedback-defaults');
    await tap(tester, 'feedback-sound-builtIn');
    io.pending = Completer<StudioFeedbackAuditionResult>();
    await tap(tester, 'feedback-play-sound');
    expect(io.auditions, 1);
    final stops = io.stops;
    await tap(tester, 'feedback-sound-off');
    expect(io.stops, greaterThan(stops));
    io.pending!.complete(
      const StudioFeedbackAuditionResult(
        sound: StudioFeedbackChannel.played,
        haptic: StudioFeedbackChannel.notRequested,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sound: Cue sent'), findsNothing);
    io.pending = null;
    await tap(tester, 'feedback-sound-builtIn');
    await tap(tester, 'feedback-play-sound');
    expect(find.text('Sound: Cue sent'), findsOneWidget);
    final acceptedStops = io.stops;
    await tap(tester, 'feedback-haptic-off');
    expect(io.stops, greaterThan(acceptedStops));
    expect(find.text('Sound: Cue sent'), findsNothing);
  });

  testWidgets('retry and repeated audition keep a verified unchanged bank', (
    tester,
  ) async {
    final io = _FeedbackIo();
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        home: ThemeFeedbackWorkbench(initial: ThemeFeedback.empty, actions: io),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'feedback-defaults');
    await tap(tester, 'feedback-sound-builtIn');
    final stops = io.stops;
    final prepares = io.prepares;
    io.nextOutcome = const StudioFeedbackAuditionResult(
      sound: StudioFeedbackChannel.unready,
      haptic: StudioFeedbackChannel.notRequested,
    );
    await tap(tester, 'feedback-play-sound');
    expect(find.text('Sound: Not ready yet. Try again.'), findsOneWidget);
    expect(io.stops, stops);
    expect(io.prepares, prepares);
    await tap(tester, 'feedback-play-sound');
    expect(find.text('Sound: Cue sent'), findsOneWidget);
    expect(io.auditions, 2);
    expect(io.stops, stops, reason: 'Retry must not discard the ready bank');
    expect(io.prepares, prepares);
    io.nextOutcome = const StudioFeedbackAuditionResult(
      sound: StudioFeedbackChannel.busy,
      haptic: StudioFeedbackChannel.notRequested,
    );
    await tap(tester, 'feedback-play-sound');
    expect(find.text('Sound: Busy. Try again.'), findsOneWidget);
    await tap(tester, 'feedback-play-sound');
    expect(find.text('Sound: Cue sent'), findsOneWidget);
    expect(io.auditions, 4);
    expect(io.stops, stops, reason: 'Repeated explicit audition keeps bank');
    expect(io.prepares, prepares);
    await tap(tester, 'feedback-sound-off');
    expect(
      io.stops,
      stops + 1,
      reason: 'A real edit invalidates accepted output',
    );
    expect(io.prepares, prepares + 1);
  });

  testWidgets('a late prior audition cannot replace the newer receipt', (
    tester,
  ) async {
    final io = _FeedbackIo();
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        home: ThemeFeedbackWorkbench(initial: ThemeFeedback.empty, actions: io),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'feedback-defaults');
    await tap(tester, 'feedback-sound-builtIn');
    final old = Completer<StudioFeedbackAuditionResult>();
    io.pending = old;
    await tap(tester, 'feedback-play-sound');
    final stops = io.stops;
    io.pending = null;
    io.nextOutcome = const StudioFeedbackAuditionResult(
      sound: StudioFeedbackChannel.busy,
      haptic: StudioFeedbackChannel.notRequested,
    );
    await tap(tester, 'feedback-play-sound');
    expect(io.stops, stops, reason: 'Unchanged repeat does not evict the bank');
    expect(find.text('Sound: Busy. Try again.'), findsOneWidget);
    old.complete(
      const StudioFeedbackAuditionResult(
        sound: StudioFeedbackChannel.played,
        haptic: StudioFeedbackChannel.notRequested,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sound: Cue sent'), findsNothing);
    expect(find.text('Sound: Busy. Try again.'), findsOneWidget);
    await tap(tester, 'feedback-haptic-off');
    expect(
      io.stops,
      stops + 1,
      reason: 'Old accepted playback is still canceled on edit',
    );
  });

  testWidgets('reset confirmation remains silent in its own route', (
    tester,
  ) async {
    final io = _FeedbackIo();
    final effects = <MethodCall>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'SystemSound.play' ||
          call.method == 'HapticFeedback.vibrate') {
        effects.add(call);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.light),
        home: ThemeFeedbackWorkbench(
          initial: ThemeFeedback(
            defaults: const ThemeFeedbackCue(sound: ThemeFeedbackSound.off()),
          ),
          actions: io,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'feedback-presets-expand');
    final reset = find.text('Reset all feedback');
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    await tester.tap(reset);
    await tester.pumpAndSettle();
    expect(find.text('Reset feedback?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(
      effects,
      isEmpty,
      reason: 'Draft modal controls do not emit raw feedback',
    );
    expect(io.auditions, 0);
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await tester.pumpAndSettle();
    expect(effects, isEmpty);
    expect(io.auditions, 0);
  });

  testWidgets('wide editor keeps searchable action list beside inspector', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1040, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _captureFonts(tester);
    final io = _FeedbackIo();
    await tester.pumpWidget(
      RepaintBoundary(
        key: _captureKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: expressiveTheme(brightness: Brightness.light),
          home: ThemeFeedbackWorkbench(
            initial: ThemeFeedback.empty,
            actions: io,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(key('feedback-inspector'), findsOneWidget);
    expect(io.auditions, 0);
    await _capture(tester, '01-feedback-wide-overview');
    expect(
      tester.widget<StudioChoicePill>(key('feedback-group-all')).selected,
      isTrue,
    );
    await tester.ensureVisible(key('feedback-search'));
    await tester.enterText(key('feedback-search'), 'Refresh all subscriptions');
    await tester.pumpAndSettle();
    await tap(tester, 'feedback-action-sourceRefreshAll');
    expect(key('feedback-action-list'), findsOneWidget);
    expect(key('feedback-inspector'), findsOneWidget);
    expect(io.auditions, 0);
    await tap(tester, 'feedback-sound-builtIn');
    await _capture(tester, '02-feedback-wide-inspector');
  });

  testWidgets(
    'active consent requires explicit enable and independent masters',
    (tester) async {
      const ref = StudioProfileRef(profileId: 'ref', revisionSha256: 'rev');
      final io = _FeedbackIo()
        ..active = ThemeProfile(
          name: 'Approved test',
          appearance: ThemeAppearance.legacy,
          light: ThemeVariant(source: ThemeColorSource.seed, seed: 0x486b82),
          dark: ThemeVariant(source: ThemeColorSource.seed, seed: 0x486b82),
          feedback: ThemeFeedback.empty.withDefaults(
            const ThemeFeedbackCue(
              sound: ThemeFeedbackSound.off(),
              haptic: ThemeFeedbackHaptic.system(),
            ),
          ),
        );
      await tester.pumpWidget(
        MaterialApp(
          theme: expressiveTheme(brightness: Brightness.light),
          home: ThemeFeedbackReviewScreen(
            actions: io,
            session: StudioSession(lease: io, activeRef: ref, appliedRef: ref),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(io.approvals, 0);
      expect(key('feedback-approval-status'), findsOneWidget);
      expect(key('feedback-device-controls'), findsOneWidget);
      expect(
        tester.getTopLeft(key('feedback-approval-status')).dy,
        lessThan(tester.getTopLeft(key('feedback-master-sound')).dy),
      );
      await tap(tester, 'feedback-master-sound');
      expect(io.sound, isFalse);
      expect(io.haptic, isTrue);
      expect(io.approvals, 0);
      await tap(tester, 'feedback-enable');
      expect(io.approvals, 1);
      expect(io.auditions, 0);
      await tap(tester, 'feedback-disable');
      expect(io.disables, 1);
      expect(io.approved, isFalse);
      io.rejectReview = true;
      await tap(tester, 'feedback-enable');
      expect(io.approvals, 1);
      expect(
        tester.widget<FilledButton>(key('feedback-enable')).onPressed,
        isNull,
      );
    },
  );
}
