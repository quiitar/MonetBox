import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lxbox/services/theme_studio/portable_theme_codec.dart';
import 'package:lxbox/services/theme_studio/theme_file_io.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.leadaxe.lxbox/utils');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'native bounded document method carries only trusted kinds, no fallback picker',
    () async {
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return {
          'status': 'picked',
          'bytes': Uint8List.fromList([1, 2, 3]),
        };
      });
      expect(await ThemeFileIO.pick(), isA<ThemePicked>());
      expect(await ThemeFileIO.pickBackground(), isA<ThemePicked>());
      expect(await ThemeFileIO.pickSound(), isA<ThemePicked>());
      expect(calls.map((c) => c.method), [
        'pickThemeDocument',
        'pickThemeDocument',
        'pickThemeDocument',
      ]);
      expect(calls[0].arguments, {'kind': 'profile'});
      expect(calls[1].arguments, {'kind': 'background'});
      expect(calls[2].arguments, {'kind': 'sound'});
    },
  );

  test(
    'one device action at a time; pending picker cannot be superseded',
    () async {
      final pending = Completer<Object?>();
      final entered = Completer<void>();
      var count = 0;
      messenger.setMockMethodCallHandler(channel, (call) {
        count++;
        if (!entered.isCompleted) entered.complete();
        return pending.future;
      });
      final first = ThemeFileIO.pick();
      await entered.future;
      final second = await ThemeFileIO.pickSound();
      expect(
        second,
        isA<ThemePickFailed>().having((x) => x.busy, 'busy', true),
      );
      expect(count, 1);
      pending.complete({'status': 'cancelled'});
      expect(await first, isA<ThemePickCancelled>());
    },
  );

  test(
    'Downloads receives only validated bytes under generated safe name',
    () async {
      final profile = await PortableThemeCodec.decode(
        await File(
          'test/fixtures/theme_studio/harbor-glass.monettheme',
        ).readAsBytes(),
      );
      var count = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        count++;
        expect(call.method, 'saveThemeDocumentToDownloads');
        final name = call.arguments['fileName'] as String;
        expect(
          name,
          matches(RegExp(r'^monetbox-theme-[0-9a-f]{12}\.monettheme$')),
        );
        final bytes = call.arguments['bytes'] as Uint8List;
        expect(await PortableThemeCodec.decode(bytes), profile);
        return {'status': 'saved', 'name': name};
      });
      final result = await ThemeFileIO.export(
        profile,
        ThemeExportTarget.downloads,
      );
      expect(result, isA<ThemeExportSaved>());
      expect(count, 1);
    },
  );
}
