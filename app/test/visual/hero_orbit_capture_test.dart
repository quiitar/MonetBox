import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/models/tunnel_status.dart';
import 'package:lxbox/screens/home/widgets/expressive_dashboard.dart';
import 'package:lxbox/widgets/expressive/expressive_theme.dart';

/// Opt-in deterministic, offline Flutter render. Fake native state changes
/// drive the real hero, not a recreation or a VPN/network engine.
void main() {
  final directory = Platform.environment['MONETBOX_HERO_CAPTURE_DIR'];
  testWidgets('capture visible compact hero orbit sequence', (tester) async {
    if (directory == null) return;
    final root = Directory(directory)..createSync(recursive: true);
    await tester.runAsync(() async {
      final font = FontLoader('Onest');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        font.addFont(
          Future.value(
            ByteData.sublistView(
              File('assets/fonts/Onest-$weight.ttf').readAsBytesSync(),
            ),
          ),
        );
      }
      await font.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          Future.value(
            ByteData.sublistView(
              File(
                'build/unit_test_assets/fonts/MaterialIcons-Regular.otf',
              ).readAsBytesSync(),
            ),
          ),
        );
      await icons.load();
    });

    final reduced =
        Platform.environment['MONETBOX_HERO_CAPTURE_REDUCED'] == '1';
    final fps =
        int.tryParse(Platform.environment['MONETBOX_HERO_CAPTURE_FPS'] ?? '') ??
        60;
    final step = Duration(microseconds: (1000000 / fps).round());
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 440);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const boundaryKey = ValueKey('capture-hero');
    const heroKey = ValueKey('expressive-vpn-button');
    var status = TunnelStatus.disconnected;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        theme: expressiveTheme(brightness: Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced,
            textScaler: const TextScaler.linear(1.7),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              final cs = Theme.of(context).colorScheme;
              final active = status == TunnelStatus.connected;
              final starting = status == TunnelStatus.connecting;
              final stopping = status == TunnelStatus.stopping;
              final statusText = switch (status) {
                TunnelStatus.disconnected => 'Не подключено',
                TunnelStatus.connecting => 'Подключение',
                TunnelStatus.connected => 'Подключено',
                TunnelStatus.stopping => 'Отключение',
                _ => 'Не подключено',
              };
              return RepaintBoundary(
                key: boundaryKey,
                child: ColoredBox(
                  color: cs.surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Column(
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Material(
                            color: cs.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 9,
                              ),
                              child: Text(
                                'MonetBox',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                          ),
                        ),
                        const Spacer(),
                        ExpressiveVpnButton(
                          size: 148,
                          active: active,
                          transitioning: starting || stopping,
                          disconnecting: stopping,
                          label: active
                              ? 'Отключить'
                              : starting
                              ? 'Отменить'
                              : stopping
                              ? 'Отключение…'
                              : 'Подключить',
                          icon: active
                              ? Icons.verified_user_outlined
                              : starting
                              ? Icons.close_rounded
                              : stopping
                              ? Icons.stop_rounded
                              : Icons.power_settings_new,
                          onPressed: stopping
                              ? null
                              : () {
                                  update(
                                    () => status = active
                                        ? TunnelStatus.stopping
                                        : starting
                                        ? TunnelStatus.disconnected
                                        : TunnelStatus.connecting,
                                  );
                                },
                        ),
                        const SizedBox(height: 12),
                        Text(
                          statusText,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const Spacer(),
                        Text(
                          'Демонстрация состояний',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    var frame = 0;
    Future<void> capture() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundaryKey),
      );
      final name = frame.toString().padLeft(5, '0');
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1);
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File(
            '${root.path}/frame-$name.png',
          ).writeAsBytesSync(data!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
      frame++;
    }

    Future<void> frames(int ms) async {
      final count = (ms * fps / 1000).round();
      for (var i = 0; i < count; i++) {
        await tester.pump(step);
        await capture();
      }
    }

    await frames(220);
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(heroKey)),
    );
    await frames(100);
    await gesture.up();
    await frames(800);
    update(() => status = TunnelStatus.connected);
    await frames(700);
    final stop = await tester.startGesture(
      tester.getCenter(find.byKey(heroKey)),
    );
    await frames(100);
    await stop.up();
    await frames(450);
    update(() => status = TunnelStatus.disconnected);
    await frames(450);
    expect(tester.takeException(), isNull);
    // ignore: avoid_print
    print('CAPTURED $frame actual Flutter frames at $fps fps');
  }, skip: directory == null);
}
