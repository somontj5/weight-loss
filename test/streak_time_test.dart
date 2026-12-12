import 'package:flutter_test/flutter_test.dart';
import 'package:weightloss/data/repositories/diary_repository_impl.dart';
import 'package:weightloss/domain/actions/action_dispatcher.dart';
import 'package:weightloss/domain/diary/diary_calc.dart';
import 'package:weightloss/domain/diary/diary_service.dart';
import 'package:weightloss/domain/diary/food_action.dart';
import 'package:weightloss/domain/context/part2_stubs.dart';
import 'package:weightloss/data/repositories/settings_repository_impl.dart';
import 'package:weightloss/domain/memory/memory_service.dart';
import 'package:weightloss/domain/streak/streak_calc.dart';
import 'package:weightloss/domain/streak/streak_service.dart';
import 'package:weightloss/domain/time/time_block.dart';
import 'package:weightloss/services/ai/fitty_persona.dart';
import 'package:weightloss/services/home_widget_bridge.dart';
import 'package:weightloss/services/ai/reply_parser.dart';
import 'package:weightloss/ui/widgets/streak_card.dart';

import 'helpers.dart';

DateTime d(int day, [int h = 12, int m = 0]) => DateTime(2026, 3, day, h, m);

void main() {
  group('курс: расчёт', () {
    final now = d(10, 15);

    test('пусто: курс 0, пропущенных нет', () {
      final s = StreakCalc.compute({}, now);
      expect(s.current, 0);
      expect(s.hasMissed, isFalse);
      expect(s.week.length, 7);
    });

    test('три дня подряд с сегодняшним', () {
      final s = StreakCalc.compute({d(8), d(9), d(10)}, now);
      expect(s.current, 3);
      expect(s.todayDone, isTrue);
      expect(s.atRisk, isFalse);
    });

    test('сегодня ещё пусто: курс не рвётся до конца дня', () {
      final s = StreakCalc.compute({d(8), d(9)}, now);
      expect(s.current, 2);
      expect(s.todayDone, isFalse);
      expect(s.atRisk, isTrue);
    });

    test('пропущенный вчерашний день рвёт курс', () {
      final s = StreakCalc.compute({d(7), d(8), d(10)}, now);
      expect(s.current, 1);
      expect(s.best, 2);
      expect(s.missedDays, contains(d(9, 0)));
    });

    test('дописали пропущенный день: курс склеивается', () {
      final before = StreakCalc.compute({d(7), d(8), d(10)}, now);
      expect(before.current, 1);
      final after = StreakCalc.compute({d(7), d(8), d(9), d(10)}, now);
      expect(after.current, 4);
      expect(after.hasMissed, isFalse);
    });

    test('дни до начала пути не считаются пропущенными', () {
      final s = StreakCalc.compute({d(9), d(10)}, now, startedAt: d(9));
      expect(s.hasMissed, isFalse);
      // регистрация раньше первой записи: промежуток пропущен
      final s2 = StreakCalc.compute({d(9), d(10)}, now, startedAt: d(6));
      expect(s2.missedDays.map((x) => x.day), [8, 7, 6]);
    });

    test('лента: отметки done/missed/today', () {
      final s = StreakCalc.compute({d(8), d(10)}, now);
      final byDay = {for (final m in s.week) m.date.day: m};
      expect(byDay[10]!.done, isTrue);
      expect(byDay[10]!.isToday, isTrue);
      expect(byDay[9]!.missed, isTrue);
      expect(byDay[8]!.done, isTrue);
      expect(byDay[7]!.missed, isFalse); // до начала пути
    });

    test('склонение: день, дня, дней', () {
      expect(StreakCalc.daysWord(1), 'день');
      expect(StreakCalc.daysWord(2), 'дня');
      expect(StreakCalc.daysWord(5), 'дней');
      expect(StreakCalc.daysWord(11), 'дней');
      expect(StreakCalc.daysWord(21), 'день');
      expect(StreakCalc.daysWord(112), 'дней');
    });

    test('тексты не содержат «дней подряд»', () {
      for (final s in [
        StreakCalc.compute({d(8), d(9), d(10)}, now),
        StreakCalc.compute({d(8), d(9)}, now),
        StreakCalc.compute({}, now),
      ]) {
        final all = '${StreakText.title(s)} ${StreakText.subtitle(s)}';
        expect(all.toLowerCase(), isNot(contains('подряд')));
      }
      expect(StreakText.askAboutDay(d(9), d(10)).toLowerCase(),
          isNot(contains('подряд')));
    });
  });

  group('log_food о прошлом дне', () {
    final now = d(10, 15);

    test('date + time: запись попадает в тот день', () {
      final r = FoodActionParser.parse({
        'description': 'Борщ',
        'kcal': 400,
        'meal': 'lunch',
        'date': '2026-03-08',
        'time': '13:30',
      }, now)!;
      expect(r.backfill, isTrue);
      expect(r.time, d(8, 13, 30));
    });

    test('date без time: берём обычный час приёма', () {
      final r = FoodActionParser.parse({
        'description': 'Омлет',
        'kcal': 300,
        'meal': 'breakfast',
        'date': '2026-03-09',
      }, now)!;
      expect(r.time, d(9, 8));
    });

    test('сегодняшняя и будущая дата — не прошлое; слишком старая тоже', () {
      expect(FoodActionParser.parseDay('2026-03-10', now), isNull);
      expect(FoodActionParser.parseDay('2026-03-12', now), isNull);
      expect(FoodActionParser.parseDay('2026-01-01', now), isNull);
      expect(FoodActionParser.parseDay('2026-03-09', now), DateTime(2026, 3, 9));
      expect(FoodActionParser.parseDay('мусор', now), isNull);
    });

    test('ночью «ужинал в 23:00» значит вчера', () {
      final night = d(10, 1, 0);
      final t = FoodActionParser.parseTime('23:00', night);
      expect(t, d(9, 23));
    });

    test('днём время из будущего игнорируется', () {
      expect(FoodActionParser.parseTime('23:00', d(10, 15)), isNull);
    });
  });

  group('пропущенный день через ActionDispatcher', () {
    late Env env;
    late DiaryService diary;
    late ActionDispatcher disp;
    late StreakService streak;
    final now = d(10, 15);

    setUp(() async {
      env = Env(now);
      await env.seedProfile();
      diary = DiaryService(DiaryRepositoryImpl(env.db), clock: () => now);
      final settings = SettingsRepositoryImpl(env.db);
      final calc = DiaryCalc(
        diary: diary,
        source: DbDiarySource(diary),
        profiles: env.profiles,
        settings: settings,
        clock: () => now,
      );
      disp = ActionDispatcher(
        memory: MemoryService(env.memory),
        diary: diary,
        calc: calc,
      );
      streak = StreakService(diary, startedAt: () async => d(7), clock: () => now);
    });

    tearDown(() => env.close());

    Future<DispatchResult> say(List<Map<String, dynamic>> actions) async {
      final id = await env.conv.addMessage(role: 'user', body: 'x');
      final parsed = ParsedReply(text: 'ok', actions: [
        for (final a in actions) AiAction(a['type'] as String, a),
      ]);
      return disp.handle(parsed, DispatchContext(userMessageId: id, now: now));
    }

    test('завтрак, обед и ужин за вчера записываются все три, курс растёт',
        () async {
      await diary.apply(const FoodLogRequest(
          op: 'add', description: 'Сегодня', kcal: 300), source: 'chat_text');
      // сегодня записано, позавчера и ранее — тоже
      for (final day in [7, 8]) {
        await diary.apply(FoodLogRequest(
            op: 'add',
            description: 'Еда $day',
            kcal: 400,
            time: d(day, 13)));
      }
      var s = await streak.state();
      expect(s.current, 1); // вчера (9-е) пропущено
      expect(s.missedDays.map((x) => x.day), [9]);

      final res = await say([
        for (final m in [
          ['breakfast', 'Каша', 300, '08:30'],
          ['lunch', 'Суп', 450, '13:10'],
          ['dinner', 'Рыба', 500, '19:00'],
        ])
          {
            'type': 'log_food',
            'op': 'add',
            'meal': m[0],
            'description': m[1],
            'kcal': m[2],
            'time': m[3],
            'date': '2026-03-09',
          }
      ]);
      expect(res.footers.single, contains('09.03'));
      expect(res.footers.single, contains('засчитан'));
      final day9 = await diary.day(d(9));
      expect(day9.length, 3);
      expect(day9.map((e) => e.eatenAt.hour), [8, 13, 19]);

      s = await streak.state();
      expect(s.hasMissed, isFalse);
      expect(s.current, 4); // 7, 8, 9, 10
    });

    test('сегодняшняя еда: по-прежнему одна запись за ответ', () async {
      final res = await say([
        {'type': 'log_food', 'description': 'А', 'kcal': 100},
        {'type': 'log_food', 'description': 'Б', 'kcal': 100, 'meal': 'dinner'},
      ]);
      expect((await diary.day(now)).length, 1);
      expect(res.ignored, isNotEmpty);
    });

    test('повтор того же блюда за тот же день не дублирует запись', () async {
      Map<String, dynamic> a() => {
            'type': 'log_food',
            'description': 'Суп',
            'kcal': 450,
            'meal': 'lunch',
            'date': '2026-03-09',
          };
      await say([a()]);
      await say([a()]);
      expect((await diary.day(d(9))).length, 1);
    });
  });

  group('блок [ВРЕМЯ]', () {
    late Env env;

    tearDown(() => env.close());

    Future<TimeBlock> make(DateTime now) async {
      env = Env(now);
      await env.seedProfile();
      final diary = DiaryService(DiaryRepositoryImpl(env.db), clock: () => now);
      await diary.apply(FoodLogRequest(
          op: 'add',
          description: 'Овсянка',
          kcal: 300,
          meal: 'breakfast',
          time: DateTime(now.year, now.month, now.day, 9, 0)));
      return TimeBlock(
        diary: diary,
        memory: env.memory,
        profiles: env.profiles,
        conversation: env.conv,
        clock: () => now,
      );
    }

    test('называет точное время, сколько прошло и просроченный обед',
        () async {
      final b = await (await make(d(10, 15, 30))).build();
      expect(b, contains('Сейчас 15:30'));
      expect(b, contains('09:00 завтрак'));
      expect(b, contains('6 ч 30 мин назад'));
      expect(b, contains('С последнего приёма пищи прошло 6 ч 30 мин'));
      expect(b, contains('долгий перерыв'));
      expect(b, contains('обед'));
      expect(b, contains('опоздание 2 ч 30 мин'));
    });

    test('утром обед ещё впереди, просрочки нет', () async {
      final b = await (await make(d(10, 10, 0))).build();
      expect(b, contains('Впереди'));
      expect(b, isNot(contains('Не записано, хотя время прошло')));
    });

    test('ночью сказано отправить спать', () async {
      final b = await (await make(d(10, 2, 0))).build();
      expect(b, contains('Сейчас ночь'));
    });

    test('TimeFmt.span', () {
      expect(TimeFmt.span(const Duration(minutes: 40)), '40 мин');
      expect(TimeFmt.span(const Duration(minutes: 120)), '2 ч');
      expect(TimeFmt.span(const Duration(minutes: 135)), '2 ч 15 мин');
      expect(TimeFmt.span(const Duration(days: 3)), '3 дн.');
    });
  });

  group('характер и промпт', () {
    final p = FittyPersona.systemPrompt;

    test('строгий, человечный, следит за временем, знает про курс', () {
      expect(p, contains('строгий'));
      expect(p, contains('[ВРЕМЯ]'));
      expect(p, contains('КУРС'));
      expect(p, contains('ПРОПУЩЕННЫЙ ДЕНЬ'));
      expect(p, contains('"date"'));
    });

    test('модели запрещено говорить «дней подряд»', () {
      expect(p, contains('Слов «дней подряд» и «серия» не говори'));
    });

    test('приветствие строгое и без «Вы»', () {
      final w = FittyPersona.welcome(
          name: 'Аня',
          kcal: 1600,
          proteinG: 100,
          fatG: 50,
          carbsG: 160,
          weeks: 12,
          paceAdjusted: false,
          effectiveWeeks: 12);
      expect(w, contains('курс'));
      expect(w.toLowerCase(), isNot(contains('подряд')));
      expect(w, isNot(contains('Вы ')));
    });
  });

  group('виджет рабочего стола', () {
    test('дни передаются номерами от 1970 года, без повторов, по порядку', () {
      expect(HomeWidgetBridge.epochDay(DateTime(1970, 1, 2)), 1);
      expect(HomeWidgetBridge.epochDay(DateTime(2026, 3, 10, 23, 59)),
          HomeWidgetBridge.epochDay(DateTime(2026, 3, 10, 0, 1)));
      final enc = HomeWidgetBridge.encodeDays(
          [d(10), d(8, 9), d(10, 20), d(9)]);
      final parts = enc.split(',').map(int.parse).toList();
      expect(parts.length, 3);
      expect(parts, [...parts]..sort());
      expect(parts[2] - parts[0], 2);
    });

    test('вне Android ничего не падает', () async {
      await HomeWidgetBridge.push({d(10)}, start: d(8));
    });
  });
}
