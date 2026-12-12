import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weightloss/ui/theme/app_theme.dart';
import 'package:weightloss/ui/widgets/fitty_avatar.dart';
import 'package:weightloss/domain/streak/streak_calc.dart';
import 'package:weightloss/ui/widgets/fitty_banner.dart';
import 'package:weightloss/ui/widgets/streak_card.dart';
import 'package:weightloss/util/plain_text.dart';

Widget _host(Widget child, double scale, {double width = 360}) {
  return MediaQuery(
    data: MediaQueryData(
      size: Size(width, 760),
      textScaler: TextScaler.linear(scale),
    ),
    child: MaterialApp(
      theme: AppTheme.light,
      builder: clampTextScale,
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );
}

void main() {
  for (final scale in [1.0, 1.3, 1.6, 2.0, 3.0]) {
    testWidgets('плашка не ломается при системном шрифте x$scale', (t) async {
      await t.pumpWidget(
        _host(
          const Padding(
            padding: EdgeInsets.all(12),
            child: FittyBanner(
              title: 'Время обеда',
              message:
                  'Пора пообедать! Расскажи, что ел, я всё запишу и подскажу, сколько осталось.',
              actionLabel: 'Открыть чат',
            ),
          ),
          scale,
        ),
      );
      expect(tester(t), isNull);
    });

    testWidgets('карточка Курс не ломается при шрифте x$scale', (t) async {
      final now = DateTime(2026, 3, 10, 15);
      final st = StreakCalc.compute({
        DateTime(2026, 3, 6),
        DateTime(2026, 3, 7),
        DateTime(2026, 3, 8),
        DateTime(2026, 3, 10),
      }, now);
      var tapped = 0;
      await t.pumpWidget(
        _host(
          StreakCardView(
            state: st,
            onTapDay: (_) => tapped++,
            onPickMissed: () {},
          ),
          scale,
          width: 320,
        ),
      );
      expect(tester(t), isNull);
      expect(find.textContaining('Курс'), findsWidgets);
      expect(find.text('Дописать пропущенный день'), findsOneWidget);
      expect(tapped, 0);
    });

    testWidgets('шапка с логотипом при шрифте x$scale', (t) async {
      await t.pumpWidget(
        _host(
          const Row(
            children: [
              FittyAvatar(size: 48),
              SizedBox(width: 12),
              Expanded(child: FittyWordmark(size: 28)),
            ],
          ),
          scale,
          width: 320,
        ),
      );
      expect(tester(t), isNull);
      expect(find.text('Fitty'), findsOneWidget);
    });
  }

  testWidgets('масштаб шрифта ограничен 1.6', (t) async {
    late double seen;
    await t.pumpWidget(
      _host(
        Builder(
          builder: (c) {
            seen = MediaQuery.textScalerOf(c).scale(10);
            return const SizedBox();
          },
        ),
        3.0,
      ),
    );
    expect(seen, closeTo(16, 0.01));
  });

  test('эмодзи вычищаются из ответов', () {
    expect(PlainText.strip('Привет! 🍎 Как дела? 😊'), 'Привет! Как дела?');
    expect(PlainText.strip('Молодец 🎉🎉\n\nПродолжаем 💪'), 'Молодец\n\nПродолжаем');
    expect(PlainText.strip('Обычный текст, 1500 ккал.'), 'Обычный текст, 1500 ккал.');
  });
}

Object? tester(WidgetTester t) => t.takeException();
