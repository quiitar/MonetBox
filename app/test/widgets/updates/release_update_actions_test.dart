import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/install_source.dart';
import 'package:lxbox/services/ota/github_ota_controller.dart';
import 'package:lxbox/services/ota/github_ota_download.dart';
import 'package:lxbox/services/ota/github_ota_release.dart';
import 'package:lxbox/services/ota/github_ota_notes.dart';
import 'package:lxbox/services/update_checker.dart';
import 'package:lxbox/widgets/updates/release_update_actions.dart';
import 'package:lxbox/widgets/expressive/expressive_widgets.dart';

void main() {
  const tag = 'v2.28.0';
  const name = 'LxBox-$tag-arm64-v8a.apk';
  late UpdateInfo release;

  setUp(() {
    final page = githubOtaReleasePage(tag);
    release = UpdateInfo(
      tag: tag,
      name: tag,
      htmlUrl: page,
      ota: GitHubOtaRelease.parse({
        'tag_name': tag,
        'html_url': page,
        'draft': false,
        'prerelease': false,
        'assets': [
          {
            'name': name,
            'state': 'uploaded',
            'size': 512,
            'browser_download_url': '$githubOtaReleases/download/$tag/$name',
            'digest': 'sha256:${'a' * 64}',
          },
        ],
      }),
    );
  });

  tearDown(() {
    InstallSourceResolver.resetForTest();
  });

  Future<void> pump(
    WidgetTester tester,
    UpdateInfo info, {
    VoidCallback? onCheckAgain,
    bool checking = false,
  }) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.7),
            disableAnimations: true,
          ),
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: ReleaseUpdateActions(
                info: info,
                onCheckAgain: onCheckAgain,
                checking: checking,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows download and browser fallback at 320 dp and 1.7×', (
    tester,
  ) async {
    await pump(tester, release);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.byType(TextButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('incoming localized notes open as text with release tag', (tester) async {
    final withNotes = UpdateInfo(
      tag: tag,
      name: tag,
      htmlUrl: release.htmlUrl,
      ota: release.ota,
      notes: GitHubOtaNotes.parse(
        '# MonetBox $tag\n<details open><summary>English</summary>\n- **New update.** Tested.\n</details>',
        tag: tag,
      ),
    );
    await pump(tester, withNotes);
    await tester.tap(find.text("What's new"));
    await tester.pumpAndSettle();
    expect(find.text("What's new · $tag"), findsOneWidget);
    expect(find.text('• New update. Tested.'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('store installations do not show GitHub download', (
    tester,
  ) async {
    InstallSourceResolver.setForTest(InstallSource.play);
    await pump(tester, release);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets('cached release info cannot enable APK download', (tester) async {
    await pump(
      tester,
      UpdateInfo(tag: tag, name: tag, htmlUrl: release.htmlUrl),
    );
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsOneWidget);
  });

  testWidgets('a fresh release keeps download primary and recheck secondary', (
    tester,
  ) async {
    var checks = 0;
    await pump(tester, release, onCheckAgain: () => checks++);
    expect(find.widgetWithText(FilledButton, 'Download APK'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Check now'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Check now'));
    expect(checks, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'cached release lets the user check again instead of downloading',
    (tester) async {
      var checks = 0;
      await pump(
        tester,
        UpdateInfo(tag: tag, name: tag, htmlUrl: release.htmlUrl),
        onCheckAgain: () => checks++,
      );
      expect(find.widgetWithText(FilledButton, 'Check now'), findsOneWidget);
      expect(find.widgetWithText(TextButton, 'View release'), findsOneWidget);
      expect(find.text('Download APK'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Check now'));
      expect(checks, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion settles during a release metadata refresh', (
    tester,
  ) async {
    await pump(
      tester,
      UpdateInfo(tag: tag, name: tag, htmlUrl: release.htmlUrl),
      onCheckAgain: () {},
      checking: true,
    );
    final control = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Checking…'),
    );
    expect(control.onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a metadata change retargets the same current CTA without ghosts',
    (tester) async {
      final latest = ValueNotifier<UpdateInfo?>(null);
      var checks = 0;
      addTearDown(latest.dispose);
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(1.7),
            ),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: ValueListenableBuilder<UpdateInfo?>(
                  valueListenable: latest,
                  builder: (_, info, _) => ReleaseUpdateActions(
                    info: info,
                    onCheckAgain: () => checks++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.widgetWithText(FilledButton, 'Check now'), findsOneWidget);
      latest.value = release;
      await tester.pump();
      expect(find.widgetWithText(FilledButton, 'Download APK'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Check now'), findsNothing);
      await tester.pump(const Duration(milliseconds: 60));
      latest.value = UpdateInfo(tag: tag, name: tag, htmlUrl: release.htmlUrl);
      await tester.pump();
      expect(find.widgetWithText(FilledButton, 'Check now'), findsOneWidget);
      expect(find.text('Download APK'), findsNothing);
      expect(find.byType(FilledButton), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Check now'));
      expect(
        checks,
        1,
        reason: 'CTA is interactive while links are still reflowing',
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  Future<void> pumpSheet(
    WidgetTester tester,
    GitHubOtaController controller, {
    required bool reducedMotion,
  }) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: const TextScaler.linear(1.7),
            disableAnimations: reducedMotion,
          ),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showExpressiveBottomSheet<void>(
                context: context,
                builder: (_) => SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ReleaseUpdateActions(
                      info: release,
                      controller: controller,
                    ),
                  ),
                ),
              ),
              child: const Text('Open update panel'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open update panel'));
    await tester.pumpAndSettle();
  }

  testWidgets('sheet reflows with live data while Cancel stays anchored', (
    tester,
  ) async {
    final transfer = _DeferredTransfer();
    final platform = _DeferredPlatform();
    final controller = GitHubOtaController(
      allowed: () => true,
      platform: platform,
      createDownload: () => transfer,
    );
    addTearDown(controller.dispose);
    await pumpSheet(tester, controller, reducedMotion: false);
    await tester.tap(find.widgetWithText(FilledButton, 'Download APK'));
    await tester.pumpAndSettle();
    final cancel = find.widgetWithText(FilledButton, 'Cancel');
    expect(cancel, findsOneWidget);
    expect(find.text('Download APK'), findsNothing);
    final surface = find.byKey(const ValueKey('ota-details-reflow'));
    final before = tester.getSize(surface).height;
    final buttonY = tester.getCenter(cancel).dy;

    transfer.report(.25);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    final mid = tester.getSize(surface).height;
    final meter = find.byType(LinearProgressIndicator);
    expect(find.text('25%'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(meter).semanticsValue, '25%');
    expect(tester.getCenter(cancel).dy, closeTo(buttonY, 2));

    // New network data interrupts the still-moving bar without lagging the
    // visible number or the accessibility value behind the real transfer.
    transfer.report(.71);
    await tester.pump();
    expect(find.text('71%'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(meter).semanticsValue, '71%');
    await tester.pumpAndSettle();
    final end = tester.getSize(surface).height;
    expect(end, greaterThan(before));
    expect(mid, greaterThan(before));
    expect(mid, lessThan(end));

    // A real Future continuation may notify during the first pump, after
    // that frame's build. Assert the authoritative phase, then paint its
    // scheduled frame without advancing any animation time.
    Future<void> renderPhase(OtaPhase expected) async {
      for (var i = 0; i < 5 && controller.phase != expected; i++) {
        await tester.pump();
      }
      expect(controller.phase, expected);
      await tester.pump();
    }

    transfer.complete();
    await renderPhase(OtaPhase.verifying);
    expect(find.text('Verifying APK…'), findsOneWidget);
    expect(cancel, findsOneWidget);
    expect(find.text('71%'), findsNothing);
    expect(find.text('Install update'), findsNothing);
    platform.finishValidation();
    await renderPhase(OtaPhase.ready);
    expect(find.widgetWithText(FilledButton, 'Install update'), findsOneWidget);
    expect(cancel, findsNothing);
    expect(platform.installs, 0);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'reduced motion is immediate and cancel can interrupt a transfer',
    (tester) async {
      final transfers = <_DeferredTransfer>[];
      final controller = GitHubOtaController(
        allowed: () => true,
        platform: _DeferredPlatform(),
        createDownload: () {
          final transfer = _DeferredTransfer();
          transfers.add(transfer);
          return transfer;
        },
      );
      addTearDown(controller.dispose);
      await pumpSheet(tester, controller, reducedMotion: true);
      await tester.tap(find.widgetWithText(FilledButton, 'Download APK'));
      await tester.pump();
      transfers.single.report(.42);
      await tester.pump();
      final meter = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(meter.value, .42);
      expect(meter.semanticsValue, '42%');
      expect(find.text('42%'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(UpdatePanelReflow),
          matching: find.byType(AnimatedSize),
        ),
        findsNothing,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(controller.phase, OtaPhase.idle);
      expect(find.text('42%'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Download APK'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Download APK'));
      await tester.pump();
      expect(transfers, hasLength(2));
      await tester.tap(find.widgetWithText(FilledButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(controller.phase, OtaPhase.idle);
      expect(tester.takeException(), isNull);
    },
  );
}

/// The UI tests drive the real OTA controller while timing only network and
/// native validation completion. No disk access, download or install occurs.
class _DeferredTransfer extends GitHubOtaDownload {
  final _result = Completer<File>();
  void Function(double)? _progress;

  @override
  Future<File> fetch(
    GitHubOtaRelease release,
    GitHubOtaAsset asset, {
    void Function(double)? onProgress,
  }) {
    _progress = onProgress;
    return _result.future;
  }

  void report(double progress) => _progress!(progress);

  void complete() {
    super.cancel();
    _result.complete(File('verified-in-test.apk'));
  }

  @override
  void cancel() {
    super.cancel();
    if (!_result.isCompleted) {
      _result.completeError(
        const OtaDownloadFailure(OtaDownloadProblem.canceled),
      );
    }
  }
}

class _DeferredPlatform implements OtaPlatform {
  final _validation = Completer<void>();
  int installs = 0;

  @override
  Future<List<String>> supportedAbis() async => ['arm64-v8a'];

  @override
  Future<void> validate(File file, String versionName) => _validation.future;

  void finishValidation() => _validation.complete();

  @override
  Future<OtaInstallResult> install(File file, String versionName) async {
    installs++;
    return OtaInstallResult.canceled;
  }

  @override
  Future<void> openInstallPermissionSettings() async {}
}
