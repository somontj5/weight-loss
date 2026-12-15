// Реальные экраны при разном масштабе шрифта: ищем переполнения и рисуем PNG.
// Запуск: LD_LIBRARY_PATH=/home/user/sqlite_lib flutter test tool/preview/screens_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:weightloss/app_deps.dart';
import 'package:weightloss/domain/entities/profile.dart';
import 'package:weightloss/domain/notifications/notification_gateway.dart';
import 'package:weightloss/domain/notifications/notification_models.dart';
import 'package:weightloss/services/ai/key_store.dart';
import 'package:weightloss/ui/providers/app_state.dart';
import 'package:weightloss/ui/providers/chat_provider.dart';
import 'package:weightloss/services/audio_playback.dart';
import 'package:weightloss/ui/screens/home_shell.dart';
import 'package:weightloss/ui/screens/onboarding_screen.dart';
import 'package:weightloss/ui/screens/profile_edit_screen.dart';
import 'package:weightloss/ui/screens/settings_screen.dart';
import 'package:weightloss/ui/nav.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

import '../../test/helpers.dart';

class _Gw implements NotificationGateway {
  @override
  Future<void> init({required void Function(String payload) onTap}) async {}
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> canScheduleExact() async => false;
  @override
  Future<void> replaceAll(List<PlannedNotif> items, {required bool exact}) async {}
  @override
  Future<String?> launchPayload() async => null;
}

Future<void> _font(String family, String path) async {
  final data = File(path).readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(data)));
  await loader.load();
}

void main() {
  for (final scale in [1.0, 1.6]) {
    for (final name in ['onboarding', 'chat', 'workouts', 'ration', 'settings', 'profile']) {
      testWidgets('$name x$scale', (t) async {
        await t.runAsync(() async {
          for (final n in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
            await _font('Manrope', 'assets/fonts/Manrope-$n.ttf');
          }
          await _font('Fraunces', 'assets/fonts/Fraunces-Wordmark.ttf');
          await _font('MaterialIcons',
              '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
        });
        final messenger = t.binding.defaultBinaryMessenger;
        for (final ch in [
          'com.llfbandit.record/messages',
          'com.llfbandit.record/events',
          'plugins.flutter.io/shared_preferences',
          'xyz.luan/audioplayers',
          'xyz.luan/audioplayers.global',
          'dexterous.com/flutter/local_notifications',
        ]) {
          messenger.setMockMethodCallHandler(MethodChannel(ch), (c) async => null);
        }
        final db = memDb();
        final deps = AppDeps.withDatabase(db,
            gateway: _Gw(), keyStore: KeyStore());
        final app = AppState(deps);
        if (name != 'onboarding') {
          final now = DateTime.now();
          await t.runAsync(() => deps.profileService.save(
                Profile(
                  name: 'Аня',
                  sex: 'female',
                  birthYear: now.year - 30,
                  heightCm: 165,
                  weightKg: 80,
                  targetWeightKg: 70,
                  waistCm: 90,
                  trainingMinutes: 30,
                  trainingSlot: 'evening',
                  onboardingDone: true,
                ),
                weeks: 12,
              ));
        }
        await t.runAsync(app.load);
        final chat = ChatProvider(deps.chat, deps.conversation, deps.media);
        homeTab.value = name == 'workouts' ? 1 : (name == 'ration' ? 2 : 0);

        Widget home;
        switch (name) {
          case 'onboarding':
            home = OnboardingScreen(onDone: (a, b, c) async {});
          case 'settings':
            home = const SettingsScreen();
          case 'profile':
            home = ProfileEditScreen(initial: app.profile!, initialWeeks: 12);
          default:
            home = const HomeShell();
        }

        final key = GlobalKey();
        t.view.physicalSize = const Size(720, 1440);
        t.view.devicePixelRatio = 2;
        addTearDown(() async {
          t.view.reset();
          await t.runAsync(db.close);
        });
        await t.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MultiProvider(
              providers: [
                Provider<AppDeps>.value(value: deps),
                ChangeNotifierProvider<AppState>.value(value: app),
                ChangeNotifierProvider<ChatProvider>.value(value: chat),
                ChangeNotifierProvider(create: (_) => AudioPlayback()),
              ],
              child: MediaQuery(
                data: MediaQueryData(
                  size: const Size(360, 720),
                  textScaler: TextScaler.linear(scale),
                  padding: const EdgeInsets.only(top: 24, bottom: 16),
                ),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.light,
                  builder: clampTextScale,
                  home: home,
                ),
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 400));
        await t.pump(const Duration(milliseconds: 400));
        final ex = t.takeException();
        final layoutProblem = ex != null && ex.toString().contains('overflow');
        await t.runAsync(() async {
          final ro =
              key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
          final img = await ro.toImage(pixelRatio: 1.0);
          final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory('/tmp/fitty_preview').createSync(recursive: true);
          File('/tmp/fitty_preview/${name}_x$scale.png')
              .writeAsBytesSync(bytes!.buffer.asUint8List());
        });
        expect(layoutProblem, isFalse, reason: '$name x$scale: $ex');
        // ошибки разборки дерева в конце теста не считаем
        t.takeException();
      });
    }
  }
}
