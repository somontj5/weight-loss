import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weightloss/data/repositories/settings_repository_impl.dart';
import 'package:weightloss/domain/actions/action_dispatcher.dart';
import 'package:weightloss/domain/workouts/exercise_catalog.dart';
import 'package:weightloss/domain/workouts/workout_log.dart';
import 'package:weightloss/domain/workouts/workout_plan.dart';
import 'package:weightloss/domain/workouts/workout_runner.dart';
import 'package:weightloss/services/ai/fitty_persona.dart';
import 'package:weightloss/ui/screens/exercise_sheet.dart';
import 'package:weightloss/ui/screens/workout_player_screen.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

import 'helpers.dart';

void main() {
  final now = DateTime(2026, 3, 10, 20);
  late Env env;
  late WorkoutPlanService svc;
  late WorkoutLog log;
  var health = '';

  setUp(() async {
    health = '';
    env = Env(now);
    await env.seedProfile();
    log = WorkoutLog(env.db, env.profiles, clock: () => now);
    svc = WorkoutPlanService(
      settings: SettingsRepositoryImpl(env.db),
      healthText: () async => health,
      trainingMinutes: () async => 20,
      clock: () => now,
    );
  });
  tearDown(() => env.close());

  group('каталог', () {
    test('15 упражнений, у каждого есть клип и постер на диске', () {
      expect(ExerciseCatalog.all.length, 15);
      final ids = ExerciseCatalog.all.map((e) => e.id).toSet();
      expect(ids.length, 15);
      for (final e in ExerciseCatalog.all) {
        expect(File(e.clipAsset).existsSync(), isTrue, reason: e.clipAsset);
        expect(File(e.posterAsset).existsSync(), isTrue, reason: e.posterAsset);
        expect(e.moves, isNotEmpty);
        expect(e.contraindications, isNotEmpty);
        expect(e.kcalMin <= e.kcalMax, isTrue);
        expect(e.minutesMin <= e.minutesMax, isTrue);
      }
    });

    test('блок для ИИ содержит все id и противопоказания', () {
      final b = ExerciseCatalog.aiBlock();
      for (final e in ExerciseCatalog.all) {
        expect(b, contains(e.id));
      }
      expect(b, contains('нельзя при'));
      expect(b, contains('острые боли в коленях или голеностопе'));
    });

    test('промпт больше не запрещает планировать и знает plan_workout', () {
      expect(FittyPersona.systemPrompt, isNot(contains('Тренировки не составляй')));
      expect(FittyPersona.systemPrompt, contains('plan_workout'));
      expect(FittyPersona.systemPrompt, contains('КАТАЛОГ УПРАЖНЕНИЙ'));
    });
  });

  group('безопасность', () {
    test('зоны распознаются из слов человека', () {
      expect(ExerciseSafety.groups('болит колено'), contains('колени'));
      expect(ExerciseSafety.groups('Боли в пояснице'), contains('поясница'));
      expect(ExerciseSafety.groups('всё хорошо'), isEmpty);
      // каждая зона из противопоказаний каталога понимается кодом
      final all = ExerciseCatalog.all
          .expand((e) => e.contraindications)
          .join('; ');
      expect(ExerciseSafety.groups(all).length, 6);
      expect(ExerciseSafety.groups('проблемы с поясничным отделом'),
          contains('поясница'));
    });

    test('при больных коленях упражнений с коленями в плане нет', () async {
      health = 'болит колено';
      final p = (await svc.auto(minutes: 30))!;
      final blocked = await svc.blockedGroups();
      expect(blocked, contains('колени'));
      for (final i in p.items) {
        expect(ExerciseSafety.conflicts(i.exercise!, blocked), isEmpty);
      }
    });

    test('plan_workout: опасное упражнение код убирает и сообщает', () async {
      health = 'болят плечи';
      final line = await PlanWorkoutHandler(svc).handle(
        {
          'exercises': [
            {'id': 'v1_2', 'minutes': 3}, // плечи в противопоказаниях
            {'id': 'v1_5', 'minutes': 2},
          ],
        },
        DispatchContext(userMessageId: 1, now: now),
      );
      expect(line, contains('Убрал'));
      expect(line, contains('v1_2'));
      final p = (await svc.current())!;
      expect(p.items.map((i) => i.id), ['v1_5']);
    });

    test('добавить в план вручную запрещённое нельзя', () async {
      health = 'боли в пояснице';
      expect(await svc.addExercise('v1_5'), isNotNull);
      expect(await svc.current(), isNull);
    });
  });

  group('план', () {
    test('автосборка укладывается во время, разминка первая, заминка последняя',
        () async {
      for (final m in [10, 15, 20, 30, 45]) {
        final p = (await svc.auto(minutes: m))!;
        expect(p.totalSec <= m * 60, isTrue, reason: '$m мин: ${p.totalSec}');
        expect(p.items.first.exercise!.role, ExerciseRole.warmup);
        expect(p.items.last.exercise!.role, ExerciseRole.cooldown);
        expect(p.items.map((i) => i.id).toSet().length, p.items.length);
        for (final i in p.items) {
          final e = i.exercise!;
          expect(i.seconds >= e.minutesMin * 60 - 1, isTrue);
          expect(i.seconds <= e.minutesMax * 60, isTrue);
        }
      }
    });

    test('plan_workout с id: порядок по ролям, диапазон длительности', () async {
      final h = PlanWorkoutHandler(svc);
      final line = await h.handle(
        {
          'title': 'Моя на 10',
          'exercises': [
            {'id': 'v1_5', 'minutes': 2},
            {'id': 'v1_2', 'minutes': 99}, // больше максимума
            {'id': 'v1_1', 'minutes': 2},
            {'id': 'нет_такого'},
          ],
        },
        DispatchContext(userMessageId: 1, now: now),
      );
      expect(line, contains('Составил тренировку'));
      final p = (await svc.current())!;
      expect(p.title, 'Моя на 10');
      expect(p.items.map((i) => i.id), ['v1_1', 'v1_2', 'v1_5']);
      expect(p.items[1].seconds, 5 * 60);
    });

    test('plan_workout без списка: код собирает сам; clear убирает', () async {
      final h = PlanWorkoutHandler(svc);
      final ctx = DispatchContext(userMessageId: 1, now: now);
      await h.handle({'minutes': 15}, ctx);
      expect((await svc.current())!.minutes <= 15, isTrue);
      await h.handle({'op': 'clear'}, ctx);
      expect(await svc.current(), isNull);
    });

    test('блок для ИИ описывает план и время из профиля', () async {
      expect(await svc.block(), contains('Плана тренировки на сегодня нет'));
      await PlanWorkoutHandler(svc)
          .handle({'minutes': 20}, DispatchContext(userMessageId: 1, now: now));
      final b = await svc.block();
      expect(b, contains('[ПЛАН ТРЕНИРОВКИ]'));
      expect(b, contains('Состав: v'));
      expect(b, contains('Время на тренировку по профилю: 20 мин'));
    });

    test('вчерашний план не показывается', () async {
      await svc.save(WorkoutPlan(
        date: DateTime(2026, 3, 9),
        title: 'старый',
        items: const [PlannedExercise('v1_1', 120)],
      ));
      expect(await svc.current(), isNull);
    });
  });

  group('плеер', () {
    WorkoutPlan twoItems() => WorkoutPlan(
          date: _d,
          title: 'Т',
          items: const [PlannedExercise('v1_1', 5), PlannedExercise('v1_2', 4)],
        );

    test('полный проход: отдых между, итог и калории', () {
      final r = WorkoutRunner(twoItems(), clock: () => now, restSec: 3)
        ..start();
      for (var i = 0; i < 5; i++) {
        r.tick();
      }
      expect(r.phase, RunPhase.rest);
      for (var i = 0; i < 3; i++) {
        r.tick();
      }
      expect(r.phase, RunPhase.exercise);
      expect(r.index, 1);
      for (var i = 0; i < 4; i++) {
        r.tick();
      }
      expect(r.finished, isTrue);
      expect(r.finishedEarly, isFalse);
      expect(r.doneCount, 2);
      expect(r.activeSec, 9);
      expect(r.kcal, greaterThanOrEqualTo(0));
      r.dispose();
    });

    test('пауза не считается активным временем и пишется отдельно', () {
      final r = WorkoutRunner(twoItems(), clock: () => now, restSec: 3)
        ..start();
      r.tick();
      r.togglePause();
      r.tick();
      r.tick();
      r.togglePause();
      expect(r.activeSec, 1);
      expect(r.pausedSec, 2);
      expect(r.pausesCount, 1);
      expect(r.logs.first.pauses, [2]);
      r.dispose();
    });

    test('пропуск и досрочный выход', () {
      final r = WorkoutRunner(twoItems(), clock: () => now, restSec: 3)
        ..start();
      r.skip();
      expect(r.logs.first.status, 'skipped');
      expect(r.index, 1);
      r.tick();
      r.stopEarly();
      expect(r.finished, isTrue);
      expect(r.finishedEarly, isTrue);
      expect(r.skippedCount, 1);
      expect(r.logs[1].status, 'stopped_early');
      r.dispose();
    });

    test('сессия попадает в журнал: сделано, пропущено, паузы', () async {
      final r = WorkoutRunner(twoItems(), clock: () => now, restSec: 0)
        ..start();
      r.tick();
      r.togglePause();
      r.tick();
      r.togglePause();
      r.skip();
      for (var i = 0; i < 4; i++) {
        r.tick();
      }
      final s = r.toSession();
      await log.addSession(
        title: s.title,
        startedAt: s.startedAt,
        activeSec: s.activeSec,
        kcal: s.kcal.round(),
        done: s.completedCount,
        skipped: s.skippedCount,
        pauses: s.pausesCount,
        pausedSec: s.pausedSec,
        finishedEarly: s.finishedEarly,
      );
      final row = await env.db.select(env.db.workoutResults).getSingle();
      expect(row.doneExercises, 1);
      expect(row.skippedExercises, 1);
      expect(row.pauses, 1);
      expect(row.pausedSeconds, 1);
      expect(row.durationSec, s.activeSec);
      expect((await log.recent()).single.title, 'Т');
      r.dispose();
    });
  });

  for (final scale in [1.0, 1.6, 3.0]) {
    testWidgets('плеер тренировки не ломается при шрифте x$scale', (t) async {
      final plan = WorkoutPlanner.build(minutes: 15, date: now)!;
      await t.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(360, 760),
            textScaler: TextScaler.linear(scale),
          ),
          child: MaterialApp(
            theme: AppTheme.light,
            builder: clampTextScale,
            home: WorkoutPlayerScreen(
              plan: plan,
              log: log,
              planService: svc,
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump();
    });
  }

  for (final scale in [1.0, 1.6, 3.0]) {
    testWidgets('карточка упражнения не ломается при шрифте x$scale', (t) async {
      for (final e in [ExerciseCatalog.all.first, ExerciseCatalog.all[8]]) {
        await t.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 760),
              textScaler: TextScaler.linear(scale),
            ),
            child: MaterialApp(
              theme: AppTheme.light,
              builder: clampTextScale,
              home: Scaffold(body: ExerciseSheet(exercise: e)),
            ),
          ),
        );
        await t.pump();
        expect(t.takeException(), isNull);
        expect(find.text('Нельзя, если'), findsOneWidget);
      }
    });
  }
}

final _d = DateTime(2026, 3, 10);
