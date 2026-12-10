import 'package:flutter_test/flutter_test.dart';
import 'package:weightloss/domain/actions/action_dispatcher.dart';
import 'package:weightloss/domain/workouts/workout_log.dart';
import 'package:weightloss/services/ai/reply_parser.dart';

import 'helpers.dart';

void main() {
  final now = DateTime(2026, 3, 10, 20);
  late Env env;
  late WorkoutLog log;

  setUp(() async {
    env = Env(now);
    await env.seedProfile();
    log = WorkoutLog(env.db, env.profiles, clock: () => now);
  });
  tearDown(() => env.close());

  test('log_workout: запись, калории по весу, сводка', () async {
    final h = LogWorkoutHandler(log);
    final line = await h.handle(
      {'minutes': 30, 'title': 'Китайские жиротопки танцы'},
      DispatchContext(userMessageId: 1, now: now),
    );
    expect(line, contains('30 мин'));
    final list = await log.recent();
    expect(list.single.title, 'Китайские жиротопки танцы');
    expect(list.single.kcal, 200); // 5 MET * 80 кг * 0,5 ч
    final b = await log.block();
    expect(b, contains('Сегодня записано: 1'));
    expect(b, contains('Дней без тренировок: 0'));
  });

  test('мусор и будущее: без минут не пишем, дата не в будущем', () async {
    final h = LogWorkoutHandler(log);
    final ctx = DispatchContext(userMessageId: 1, now: now);
    expect(await h.handle({'minutes': 0}, ctx), isNull);
    expect(await h.handle({'title': 'x'}, ctx), isNull);
    await h.handle({'minutes': '20', 'date': '2030-01-01'}, ctx);
    expect((await log.recent()).single.date.isAfter(now), isFalse);
  });

  test('вчерашняя тренировка и удаление', () async {
    final h = LogWorkoutHandler(log);
    await h.handle(
        {'minutes': 40, 'date': '2026-03-09', 'intensity': 'high'},
        DispatchContext(userMessageId: 1, now: now));
    final e = (await log.recent()).single;
    expect(e.kcal, 373); // 7 MET * 80 кг * 40/60 ч
    await log.remove(e.id);
    expect(await log.recent(), isEmpty);
    expect(await log.block(), contains('ещё не было'));
  });

  test('парсер понимает log_workout', () {
    final p = ReplyParser.parse(
        '{"reply":"ок","actions":[{"type":"log_workout","minutes":25}]}');
    expect(p.actions.single.type, 'log_workout');
  });
}
