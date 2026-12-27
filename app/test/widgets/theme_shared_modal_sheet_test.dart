import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/theme_profile.dart';
import 'package:lxbox/ui/motion/expressive_motion.dart';
import 'package:lxbox/ui/theme/resolved_theme_appearance.dart';
import 'package:lxbox/widgets/app_bottom_sheet.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

const _open = ValueKey('open-modal');
const _content = ValueKey('sheet-content');
const _close = ValueKey('close-modal');

class _Observer extends NavigatorObserver {
  ModalBottomSheetRoute<void>? sheet;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is ModalBottomSheetRoute<void>) sheet = route;
  }
}

ThemeData _theme({
  ThemeMotion motion = ThemeMotion.normal,
  ThemeComponentCustomization? sheet,
  ThemeMotionCustomization? motionOverride,
}) {
  final legacy = expressiveTheme(brightness: Brightness.light);
  return expressiveTheme(
    brightness: Brightness.light,
    resolved: ResolvedThemeAppearance(
      colors: legacy.colorScheme,
      appearance: ThemeAppearance.legacy.copyWith(motion: motion),
      personalization: ThemePersonalization(
        components: {ThemeComponentId.sheet: ?sheet},
        motion: {ThemeMotionGroup.sheets: ?motionOverride},
      ),
    ),
  );
}

Future<_Observer> _mount(
  WidgetTester tester, {
  required ThemeData theme,
  bool expressive = false,
  bool reduced = false,
  bool keyboardInset = true,
  bool safeBottom = true,
  bool isDismissible = true,
  bool useRootNavigator = false,
  ShapeBorder? customShape,
  AnimationStyle? explicitMotion,
  double textScale = 1,
  ValueChanged<MediaQueryData>? observeInsets,
}) async {
  final observer = _Observer();
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      navigatorObservers: [observer],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              key: _open,
              onPressed: () async {
                Widget content(BuildContext _) => Builder(
                  builder: (context) {
                    observeInsets?.call(MediaQuery.of(context));
                    return SizedBox(
                      key: _content,
                      width: double.infinity,
                      height: 96,
                      child: Center(
                        child: TextButton(
                          key: _close,
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close sheet'),
                        ),
                      ),
                    );
                  },
                );
                if (expressive) {
                  await showExpressiveBottomSheet<void>(
                    context: context,
                    builder: content,
                    showDragHandle: false,
                    keyboardInset: keyboardInset,
                    safeBottom: safeBottom,
                    isDismissible: isDismissible,
                    useRootNavigator: useRootNavigator,
                  );
                } else {
                  await showAppBottomSheet<void>(
                    context: context,
                    builder: content,
                    isScrollControlled: true,
                    showDragHandle: false,
                    keyboardInset: keyboardInset,
                    safeBottom: safeBottom,
                    isDismissible: isDismissible,
                    useRootNavigator: useRootNavigator,
                    shape: customShape,
                    sheetAnimationStyle: explicitMotion,
                  );
                }
              },
              child: const Text('Open sheet'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(_open));
  await tester.pump();
  return observer;
}

Future<void> _dismiss(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(_close));
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox.shrink());
}

void main() {
  void viewport(WidgetTester tester, {double width = 412}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
  }

  testWidgets('unchanged legacy sheet baselines and no extra geometry', (
    tester,
  ) async {
    viewport(tester);
    final theme = expressiveTheme(brightness: Brightness.light);
    for (final expressive in [false, true]) {
      final observer = await _mount(
        tester,
        theme: theme,
        expressive: expressive,
      );
      expect(
        observer.sheet!.transitionDuration,
        expressive
            ? ExpressiveMotion.spatial
            : const Duration(milliseconds: 250),
      );
      expect(
        observer.sheet!.reverseTransitionDuration,
        expressive
            ? ExpressiveMotion.reverse
            : const Duration(milliseconds: 200),
      );
      await tester.pumpAndSettle();
      final sheet = tester.getRect(find.byType(BottomSheet));
      expect(tester.getRect(find.byKey(_content)), sheet);
      await _dismiss(tester);
    }
  });

  testWidgets('both helpers apply the same sheet geometry exactly once', (
    tester,
  ) async {
    viewport(tester);
    for (final expressive in [false, true]) {
      for (final (padding, gap) in [(8, 2), (24, 16)]) {
        final theme = _theme(
          sheet: ThemeComponentCustomization(
            paddingDp: padding,
            gapDp: gap,
            cornerRadiusDp: 30,
          ),
        );
        await _mount(tester, theme: theme, expressive: expressive);
        await tester.pumpAndSettle();
        final sheet = tester.getRect(find.byType(BottomSheet));
        final content = tester.getRect(find.byKey(_content));
        expect(content.left - sheet.left, padding);
        expect(sheet.right - content.right, padding);
        expect(content.top - sheet.top, gap);
        expect(sheet.bottom - content.bottom, gap);
        final material = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(BottomSheet),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(
          (material.shape! as RoundedRectangleBorder).borderRadius,
          const BorderRadius.vertical(top: Radius.circular(30)),
        );
        await _dismiss(tester);
      }
    }
  });

  testWidgets('both helpers obey group off, global off and system reduction', (
    tester,
  ) async {
    viewport(tester);
    for (final expressive in [false, true]) {
      for (final (theme, reduced) in [
        (
          _theme(motionOverride: ThemeMotionCustomization(enabled: false)),
          false,
        ),
        (
          _theme(
            motion: ThemeMotion.off,
            motionOverride: ThemeMotionCustomization(enabled: true),
          ),
          false,
        ),
        (expressiveTheme(brightness: Brightness.light), true),
      ]) {
        final observer = await _mount(
          tester,
          theme: theme,
          expressive: expressive,
          reduced: reduced,
        );
        expect(observer.sheet!.transitionDuration, Duration.zero);
        expect(observer.sheet!.reverseTransitionDuration, Duration.zero);
        expect(tester.getRect(find.byKey(_content)).bottom, 800);
        await _dismiss(tester);
      }
    }
  });

  testWidgets(
    'sheet duration scales once and respects existing transition budget',
    (tester) async {
      viewport(tester);
      final theme = _theme(
        motionOverride: ThemeMotionCustomization(
          durationPermille: 1250,
          spatialStyle: ThemeSpatialStyle.settle,
          intensityPermille: 400,
        ),
      );
      for (final expressive in [false, true]) {
        final observer = await _mount(
          tester,
          theme: theme,
          expressive: expressive,
        );
        expect(
          observer.sheet!.transitionDuration,
          Duration(milliseconds: expressive ? 350 : 313),
        );
        expect(
          observer.sheet!.reverseTransitionDuration,
          Duration(milliseconds: expressive ? 325 : 250),
        );
        final curve = observer.sheet!.sheetAnimationStyle!.curve!;
        expect(curve.transform(.5), inInclusiveRange(0, 1));
        expect(curve.transform(0), 0);
        expect(curve.transform(1), 1);
        await _dismiss(tester);
      }
    },
  );

  testWidgets(
    'compact 1.7x sheet bounds geometry and consumes bottom/keyboard once',
    (tester) async {
      viewport(tester, width: 320);
      final theme = _theme(
        sheet: ThemeComponentCustomization(paddingDp: 24, gapDp: 16),
      );
      for (final expressive in [false, true]) {
        for (final keyboard in [false, true]) {
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard ? 160 : 0);
          tester.view.padding = FakeViewPadding(bottom: keyboard ? 0 : 28);
          tester.view.viewPadding = const FakeViewPadding(bottom: 28);
          MediaQueryData? observed;
          await _mount(
            tester,
            theme: theme,
            expressive: expressive,
            textScale: 1.7,
            observeInsets: (mq) => observed = mq,
          );
          await tester.pumpAndSettle();
          final sheet = tester.getRect(find.byType(BottomSheet));
          final content = tester.getRect(find.byKey(_content));
          expect(content.left - sheet.left, inInclusiveRange(8, 16));
          expect(content.top - sheet.top, 16);
          expect(sheet.bottom - content.bottom, 16 + (keyboard ? 160 : 28));
          expect(observed!.viewInsets.bottom, 0);
          expect(observed!.padding.bottom, 0);
          expect(find.byKey(_close).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _dismiss(tester);
        }
      }
    },
  );

  testWidgets(
    'explicit shape, dismissibility, and opt-out insets remain caller owned',
    (tester) async {
      viewport(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 160);
      tester.view.padding = const FakeViewPadding(bottom: 0);
      tester.view.viewPadding = const FakeViewPadding(bottom: 28);
      const shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(13)),
      );
      final theme = _theme(
        sheet: ThemeComponentCustomization(
          paddingDp: 12,
          gapDp: 4,
          cornerRadiusDp: 30,
        ),
        motion: ThemeMotion.off,
      );
      MediaQueryData? observed;
      final observer = await _mount(
        tester,
        theme: theme,
        keyboardInset: false,
        safeBottom: false,
        isDismissible: false,
        customShape: shape,
        explicitMotion: const AnimationStyle(
          duration: Duration(milliseconds: 77),
        ),
        useRootNavigator: true,
        observeInsets: (mq) => observed = mq,
      );
      await tester.pumpAndSettle();
      expect(observer.sheet!.barrierDismissible, isFalse);
      expect(observer.sheet!.transitionDuration, Duration.zero);
      expect(tester.widget<BottomSheet>(find.byType(BottomSheet)).shape, shape);
      expect(observed!.viewInsets.bottom, 160);
      final sheet = tester.getRect(find.byType(BottomSheet));
      final content = tester.getRect(find.byKey(_content));
      expect(sheet.bottom - content.bottom, 4);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byKey(_close), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _dismiss(tester);
    },
  );
}
