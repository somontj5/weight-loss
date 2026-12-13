import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:weightloss/domain/workouts/workout_plan.dart';
import 'package:weightloss/models/workout_session.dart';

enum RunPhase { exercise, rest, finished }

/// Ход тренировки: упражнение, отдых, пауза, пропуск, досрочный выход.
/// Время считает метод [tick] (раз в секунду): в тестах его вызывают вручную.
class WorkoutRunner extends ChangeNotifier {
  WorkoutRunner(
    this.plan, {
    DateTime Function()? clock,
    this.restSec = kRestSec,
  }) : _clock = clock ?? DateTime.now,
       startedAt = (clock ?? DateTime.now)() {
    for (final i in plan.items) {
      logs.add(
        ExerciseLog(
          exerciseId: i.id,
          name: i.exercise?.title ?? i.id,
          plannedSec: i.seconds,
          plannedRestSec: restSec,
        ),
      );
    }
    _remaining = plan.items.first.seconds;
  }

  final WorkoutPlan plan;
  final int restSec;
  final DateTime Function() _clock;
  final DateTime startedAt;
  final List<ExerciseLog> logs = [];

  Timer? _timer;
  int index = 0;
  RunPhase phase = RunPhase.exercise;
  bool paused = false;
  bool finishedEarly = false;
  int _remaining = 0;
  int _pauseCurrent = 0;
  int pausedSec = 0;
  DateTime? finishedAt;

  int get remaining => _remaining;
  int get total => plan.items.length;
  PlannedExercise get current => plan.items[index];
  PlannedExercise? get next => index + 1 < total ? plan.items[index + 1] : null;
  bool get finished => phase == RunPhase.finished;

  int get activeSec => logs.fold(0, (s, l) => s + l.actualSec.round());
  int get kcal => logs.fold<double>(0, (s, l) => s + l.kcal).round();
  int get doneCount => logs.where((l) => l.status == 'completed').length;
  int get skippedCount => logs.where((l) => l.status == 'skipped').length;
  int get pausesCount => logs.fold(0, (a, l) => a + l.pauses.length);

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    _begin(0);
  }

  void _begin(int i) {
    index = i;
    phase = RunPhase.exercise;
    _remaining = plan.items[i].seconds;
    logs[i].status = 'stopped_early'; // пока идёт: если выйдет, так и останется
    notifyListeners();
  }

  /// Одна секунда времени.
  void tick() {
    if (finished) return;
    if (paused) {
      pausedSec++;
      _pauseCurrent++;
      notifyListeners();
      return;
    }
    final l = logs[index];
    if (phase == RunPhase.exercise) {
      l.actualSec += 1;
      final e = plan.items[index].exercise;
      if (e != null) l.kcal += e.kcalPerMin / 60;
    } else {
      l.restActualSec += 1;
    }
    _remaining--;
    if (_remaining <= 0) _advance();
    notifyListeners();
  }

  void _advance() {
    final l = logs[index];
    if (phase == RunPhase.exercise) {
      l.status = 'completed';
      if (index + 1 >= total) {
        _finish(early: false);
        return;
      }
      if (restSec <= 0) {
        _begin(index + 1);
        return;
      }
      phase = RunPhase.rest;
      _remaining = restSec;
    } else {
      l.restOutcome = 'completed';
      _begin(index + 1);
    }
  }

  void togglePause() {
    if (finished) return;
    if (paused) {
      if (_pauseCurrent > 0) logs[index].pauses.add(_pauseCurrent);
      _pauseCurrent = 0;
      paused = false;
    } else {
      paused = true;
      _pauseCurrent = 0;
    }
    notifyListeners();
  }

  /// Пропустить текущее упражнение (или отдых после него).
  void skip() {
    if (finished) return;
    _closePause();
    final l = logs[index];
    if (phase == RunPhase.rest) {
      l.restOutcome = 'skipped';
      _begin(index + 1);
      return;
    }
    l.status = 'skipped';
    l.restOutcome = 'omitted';
    if (index + 1 >= total) {
      _finish(early: false);
    } else {
      _begin(index + 1);
    }
  }

  /// Закончить раньше времени.
  void stopEarly() {
    if (finished) return;
    _closePause();
    final l = logs[index];
    if (phase == RunPhase.exercise) {
      l.status = l.actualSec > 0 ? 'stopped_early' : 'not_started';
    }
    for (var i = index + 1; i < total; i++) {
      logs[i].status = 'not_started';
    }
    _finish(early: true);
  }

  void _closePause() {
    if (paused) {
      if (_pauseCurrent > 0) logs[index].pauses.add(_pauseCurrent);
      _pauseCurrent = 0;
      paused = false;
    }
  }

  void _finish({required bool early}) {
    finishedEarly = early;
    phase = RunPhase.finished;
    finishedAt = _clock();
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  WorkoutSession toSession() => WorkoutSession(
    startedAt: startedAt,
    title: plan.title,
    plannedSec: plan.totalSec,
    activeSec: activeSec,
    pausedSec: pausedSec,
    kcal: logs.fold<double>(0, (s, l) => s + l.kcal),
    finishedEarly: finishedEarly,
    logs: logs,
  );

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
