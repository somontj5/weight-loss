import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'package:weightloss/data/db/app_database.dart';
import 'package:weightloss/domain/actions/action_dispatcher.dart';
import 'package:weightloss/domain/entities/part2_entities.dart';
import 'package:weightloss/domain/repositories/repositories.dart';
import 'package:weightloss/models/workout_session.dart';

/// Одна записанная тренировка (человек занимался сам, по видео).
class WorkoutEntry {
  const WorkoutEntry({
    required this.id,
    required this.date,
    required this.title,
    required this.minutes,
    required this.kcal,
    this.session,
    this.finishedEarly = false,
  });
  final int id;
  final DateTime date;
  final String title;
  final int minutes;
  final int kcal;

  /// Сценарий: какие упражнения были, что сделано и пропущено.
  /// null у тренировок, записанных вручную или со слов человека.
  final WorkoutSession? session;
  final bool finishedEarly;
}

/// Журнал тренировок. Сюда попадают тренировки из плеера приложения, а
/// также те, о которых человек рассказал Fitty (сам занимался по видео).
/// Данные лежат в таблице workout_results (миграция БД не нужна).
class WorkoutLog {
  WorkoutLog(this._db, this._profiles, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final ProfileRepository _profiles;
  final DateTime Function() _clock;

  /// Счётчик изменений: на него подписан экран «Тренировки».
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static const defaultTitle = 'Танцевальная тренировка';

  /// MET по интенсивности. Танцы-жиросжигатели обычно средние.
  static double metFor(String? intensity) => switch (intensity) {
    'light' => 3.5,
    'high' => 7.0,
    _ => 5.0,
  };

  static int estimateKcal({
    required int minutes,
    required double weightKg,
    double met = 5.0,
  }) => (met * weightKg * (minutes / 60)).round();

  Future<int> add({
    required String title,
    required int minutes,
    DateTime? date,
    String? intensity,
    int? kcal,
  }) async {
    final now = _clock();
    final min = minutes.clamp(1, 300);
    var at = date ?? now;
    if (at.isAfter(now)) at = now;
    if (now.difference(at).inDays > 60) at = now;
    final p = await _profiles.getProfile();
    final k =
        kcal ??
        estimateKcal(
          minutes: min,
          weightKg: p?.weightKg ?? 70,
          met: metFor(intensity),
        );
    final t = title.trim().isEmpty ? defaultTitle : title.trim();
    final id = await _db
        .into(_db.workoutResults)
        .insert(
          WorkoutResultsCompanion.insert(
            startedAt: at,
            finishedAt: Value(at.add(Duration(minutes: min))),
            status: 'completed',
            durationSec: Value(min * 60),
            kcal: Value(k),
            note: Value(t),
          ),
        );
    revision.value++;
    return id;
  }

  /// Запись тренировки из плеера: с числом сделанных и пропущенных
  /// упражнений, паузами и честной длительностью (без пауз).
  Future<int> addSession({
    required String title,
    required DateTime startedAt,
    required int activeSec,
    required int kcal,
    required int done,
    required int skipped,
    required int pauses,
    required int pausedSec,
    required bool finishedEarly,
    WorkoutSession? session,
    int? workoutId,
  }) async {
    final t = title.trim().isEmpty ? defaultTitle : title.trim();
    final id = await _db
        .into(_db.workoutResults)
        .insert(
          WorkoutResultsCompanion.insert(
            workoutId: Value(workoutId),
            detailsJson: Value(
              session == null ? null : jsonEncode(session.toJson()),
            ),
            startedAt: startedAt,
            finishedAt: Value(
              startedAt.add(Duration(seconds: activeSec + pausedSec)),
            ),
            status: finishedEarly ? 'aborted' : 'completed',
            doneExercises: Value(done),
            skippedExercises: Value(skipped),
            pauses: Value(pauses),
            pausedSeconds: Value(pausedSec),
            durationSec: Value(activeSec),
            kcal: Value(kcal),
            note: Value(t),
          ),
        );
    revision.value++;
    return id;
  }

  Future<void> remove(int id) async {
    await (_db.delete(_db.workoutResults)..where((r) => r.id.equals(id))).go();
    revision.value++;
  }

  /// Все записи за всё время, свежие сверху.
  Future<List<WorkoutEntry>> all() => recent(limit: 100000);

  static WorkoutSession? _parse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw);
      return m is Map ? WorkoutSession.fromJson(Map<String, dynamic>.from(m)) : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<WorkoutEntry>> recent({int limit = 60}) async {
    final rows =
        await (_db.select(_db.workoutResults)
              ..where(
                (r) =>
                    r.status.equals('completed') |
                    (r.status.equals('aborted') &
                        r.durationSec.isBiggerThanValue(0)),
              )
              ..orderBy([(r) => OrderingTerm.desc(r.startedAt)])
              ..limit(limit))
            .get();
    return [
      for (final r in rows)
        WorkoutEntry(
          id: r.id,
          date: r.startedAt,
          title: r.note ?? defaultTitle,
          minutes: (r.durationSec / 60).round(),
          kcal: r.kcal,
          session: _parse(r.detailsJson),
          finishedEarly: r.status == 'aborted',
        ),
    ];
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Короткая сводка фактов для Fitty (решает и спрашивает он сам).
  Future<String> block() async {
    final now = _clock();
    final list = await recent(limit: 60);
    final today = _day(now);
    final todayList = list.where((e) => !_day(e.date).isBefore(today)).toList();
    final weekFrom = today.subtract(const Duration(days: 6));
    final week = list.where((e) => !_day(e.date).isBefore(weekFrom)).toList();
    final b = StringBuffer('[СВОДКА ТРЕНИРОВОК] (только факты)\n');
    if (todayList.isEmpty) {
      b.writeln('Сегодня тренировка не записана.');
    } else {
      final m = todayList.fold<int>(0, (s, e) => s + e.minutes);
      b.writeln('Сегодня записано: ${todayList.length} шт., $m мин.');
    }
    if (list.isEmpty) {
      b.writeln('Тренировок в журнале ещё не было.');
    } else {
      final days = today.difference(_day(list.first.date)).inDays;
      b.writeln('Дней без тренировок: $days.');
    }
    final wm = week.fold<int>(0, (s, e) => s + e.minutes);
    final wk = week.fold<int>(0, (s, e) => s + e.kcal);
    b.writeln('За 7 дней: ${week.length} тренировок, $wm мин, ~$wk ккал.');
    return b.toString().trimRight();
  }
}

/// Источник блока [ТРЕНИРОВКИ] для ContextAssembler.
class DbWorkoutHistorySource implements WorkoutHistorySource {
  DbWorkoutHistorySource(this._log);
  final WorkoutLog _log;

  @override
  Future<List<WorkoutBrief>> recent(DateTime now, {int limit = 5}) async {
    final list = await _log.recent(limit: limit);
    return [
      for (final e in list)
        WorkoutBrief(
          date: e.date,
          title: e.title,
          status: 'выполнена',
          minutes: e.minutes,
          kcal: e.kcal,
        ),
    ];
  }
}

/// log_workout: {"minutes":30,"title":"Китайские жиротопки танцы",
/// "intensity":"light|medium|high","date":"2026-03-10"}.
class LogWorkoutHandler extends ActionHandler {
  LogWorkoutHandler(this._log);
  final WorkoutLog _log;

  @override
  String get type => 'log_workout';

  @override
  Future<String?> handle(Map<String, dynamic> data, DispatchContext ctx) async {
    final raw = data['minutes'] ?? data['duration_min'] ?? data['duration'];
    final minutes = raw is num ? raw.round() : int.tryParse('$raw'.trim());
    if (minutes == null || minutes <= 0) return null;
    DateTime? date;
    final d = data['date']?.toString();
    if (d != null && d.isNotEmpty) date = DateTime.tryParse(d);
    if (date != null && date.hour == 0 && date.minute == 0) {
      // дата без времени: ставим полдень, но не в будущее
      date = DateTime(date.year, date.month, date.day, 12);
    }
    final kcalRaw = data['kcal'];
    await _log.add(
      title: data['title']?.toString() ?? '',
      minutes: minutes,
      date: date,
      intensity: data['intensity']?.toString(),
      kcal: kcalRaw is num && kcalRaw > 0 ? kcalRaw.round() : null,
    );
    final last = (await _log.recent(limit: 1)).firstOrNull;
    final k = last?.kcal ?? 0;
    return 'Записал тренировку: ${last?.minutes ?? minutes} мин'
        '${k > 0 ? ', ~$k ккал' : ''}';
  }
}
