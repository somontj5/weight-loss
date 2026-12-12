// Рисует превью экранов в PNG: flutter test tool/preview/preview_test.dart
// Результат: /tmp/fitty_preview/*.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weightloss/models/chat_message.dart';
import 'package:weightloss/ui/theme/app_theme.dart';
import 'package:weightloss/ui/widgets/fitty_avatar.dart';
import 'package:weightloss/ui/widgets/fitty_banner.dart';
import 'package:weightloss/ui/widgets/message_bubble.dart';

Future<void> _font(String family, String path) async {
  final data = File(path).readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(data))));
  await loader.load();
}

Widget _screen() {
  return Builder(
    builder: (context) => Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              color: AppColors.card,
              child: const Row(
                children: [
                  FittyAvatar(size: 48),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittyWordmark(size: 28),
                        SizedBox(height: 2),
                        Text('онлайн',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textSoft)),
                      ],
                    ),
                  ),
                  Icon(Icons.settings_rounded, color: AppColors.textSoft),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: FittyBanner(
                title: 'Время обеда',
                message:
                    'Пора пообедать! Расскажи, что ел, я всё запишу и подскажу, сколько осталось.',
                actionLabel: 'Открыть чат',
                onClose: _noop,
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  MessageBubble(
                    message: ChatMessage(
                        id: '1',
                        sender: Sender.fitty,
                        text:
                            'Привет, Аня! Я Fitty, буду рядом на всём пути. Твоя норма около 1650 ккал в день.'),
                  ),
                  MessageBubble(
                    message: ChatMessage(
                        id: '2',
                        sender: Sender.user,
                        text: 'Позавтракала овсянкой с яблоком'),
                  ),
                  MessageBubble(
                    message: ChatMessage(
                        id: '3',
                        sender: Sender.fitty,
                        text:
                            'Отлично, записал. Завтрак примерно 380 ккал. Осталось около 1270 ккал.'),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: FittyBanner(
                kind: BannerKind.success,
                message: 'Данные обновлены, норма пересчитана',
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void _noop() {}

void main() {
  for (final scale in [1.0, 1.6]) {
    testWidgets('preview x$scale', (t) async {
      await t.runAsync(() async {
        for (final n in ['Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
          await _font('Manrope', 'assets/fonts/Manrope-$n.ttf');
        }
        await _font('Fraunces', 'assets/fonts/Fraunces-Wordmark.ttf');
        await _font('MaterialIcons',
            '/opt/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
      });
      final key = GlobalKey();
      t.view.physicalSize = const Size(720, 1400);
      t.view.devicePixelRatio = 2;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            builder: clampTextScale,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 700),
                textScaler: TextScaler.linear(scale),
                padding: const EdgeInsets.only(top: 24),
              ),
              child: _screen(),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      await t.runAsync(() async {
        final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final img = await ro.toImage(pixelRatio: 1.0);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        Directory('/tmp/fitty_preview').createSync(recursive: true);
        File('/tmp/fitty_preview/chat_x$scale.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    });
  }
}
