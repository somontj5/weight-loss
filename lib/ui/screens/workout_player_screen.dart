import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'package:weightloss/domain/workouts/workout_log.dart';
import 'package:weightloss/domain/workouts/workout_plan.dart';
import 'package:weightloss/domain/workouts/workout_runner.dart';
import 'package:weightloss/services/workout_music.dart';
import 'package:weightloss/ui/theme/app_theme.dart';
import 'package:weightloss/ui/widgets/exercise_video.dart';

/// Плеер тренировки: клип упражнения, таймер, пауза, пропуск, отдых.
/// После конца пишет тренировку в журнал и отмечает план выполненным.
class WorkoutPlayerScreen extends StatefulWidget {
  const WorkoutPlayerScreen({
    super.key,
    required this.plan,
    required this.log,
    required this.planService,
    this.restSec = kRestSec,
    this.music,
  });

  /// Можно подменить в тестах.
  final WorkoutMusic? music;
  final WorkoutPlan plan;
  final WorkoutLog log;
  final WorkoutPlanService planService;
  final int restSec;

  @override
  State<WorkoutPlayerScreen> createState() => _WorkoutPlayerScreenState();
}

class _WorkoutPlayerScreenState extends State<WorkoutPlayerScreen> {
  late final WorkoutRunner _r;
  late final WorkoutMusic _music;
  bool _saved = false;
  bool _saving = false;
  int _loggedKcal = 0;

  @override
  void initState() {
    super.initState();
    _r = WorkoutRunner(widget.plan, restSec: widget.restSec);
    _r.start();
    _r.addListener(_onChange);
    _music = widget.music ?? WorkoutMusic();
    _music.addListener(_onMusic);
    _music.init().then((_) => _syncMusic());
    try {
      WakelockPlus.enable();
    } catch (_) {}
  }

  void _onMusic() {
    if (mounted) setState(() {});
  }

  /// Музыка играет, пока идёт тренировка и нет паузы; в отдых тише.
  void _syncMusic() {
    if (!mounted) return;
    if (_r.finished) {
      _music.stop();
    } else {
      _music.setActive(
        !_r.paused,
        rest: _r.phase == RunPhase.rest,
      );
    }
  }

  void _onChange() {
    if (!mounted) return;
    setState(() {});
    _syncMusic();
    if (_r.finished && !_saved && !_saving) _save();
  }

  Future<void> _save() async {
    _saving = true;
    final s = _r.toSession();
    // Совсем ничего не сделал: в журнал не пишем.
    if (s.activeSec > 0) {
      _loggedKcal = s.kcal.round();
      await widget.log.addSession(
        title: s.title,
        startedAt: s.startedAt,
        activeSec: s.activeSec,
        kcal: s.kcal.round(),
        done: s.completedCount,
        skipped: s.skippedCount,
        pauses: s.pausesCount,
        pausedSec: s.pausedSec,
        finishedEarly: s.finishedEarly,
        session: s,
      );
      if (!s.finishedEarly) await widget.planService.markDone();
    }
    _saved = true;
    _saving = false;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    try {
      WakelockPlus.disable();
    } catch (_) {}
    _r.removeListener(_onChange);
    _music.removeListener(_onMusic);
    if (widget.music == null) _music.dispose();
    _r.dispose();
    super.dispose();
  }

  Future<bool> _confirmExit() async {
    if (_r.finished) return true;
    final wasPaused = _r.paused;
    if (!wasPaused) _r.togglePause();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Закончить тренировку?'),
        content: const Text('Сделанное сохраню в журнал.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Продолжить'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Закончить'),
          ),
        ],
      ),
    );
    if (ok == true) {
      _r.stopEarly();
      return false; // остаёмся на экране итога
    }
    if (!wasPaused && _r.paused) _r.togglePause();
    return false;
  }

  static String _mmss(int s) {
    final m = s ~/ 60;
    final r = s % 60;
    return '${m.toString().padLeft(2, '0')}:${r.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _r.finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmExit();
      },
      child: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(
          backgroundColor: AppColors.card,
          elevation: 0,
          title: Text(
            _r.finished ? 'Итог' : widget.plan.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            if (!_r.finished)
              IconButton(
                icon: Icon(
                  _music.enabled
                      ? Icons.music_note_rounded
                      : Icons.music_off_rounded,
                ),
                tooltip:
                    _music.enabled ? 'Выключить музыку' : 'Включить музыку',
                onPressed: _music.toggle,
              ),
          ],
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Закрыть',
            onPressed: () async {
              if (_r.finished) {
                Navigator.pop(context);
              } else {
                await _confirmExit();
              }
            },
          ),
        ),
        body: SafeArea(child: _r.finished ? _summary() : _running()),
      ),
    );
  }

  Widget _running() {
    final cur = _r.current;
    final e = cur.exercise!;
    final isRest = _r.phase == RunPhase.rest;
    final shown = isRest ? _r.next!.exercise! : e;
    final big = _r.paused ? 'Пауза' : (isRest ? 'Отдых' : _mmss(_r.remaining));
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight - 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                isRest
                    ? 'Отдых, дальше ${_r.index + 2} из ${_r.total}'
                    : 'Упражнение ${_r.index + 1} из ${_r.total}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textSoft,
                ),
              ),
              const SizedBox(height: 4),
              LinearProgressIndicator(
                value: (_r.index + (isRest ? 1 : 0)) / _r.total,
                minHeight: 6,
                backgroundColor: AppColors.border,
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(3),
              ),
              const SizedBox(height: 12),
              ExerciseVideo(
                key: ValueKey('${shown.id}${isRest ? 'r' : ''}'),
                exercise: shown,
                paused: _r.paused,
              ),
              const SizedBox(height: 12),
              Text(
                shown.title,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: isRest ? AppColors.accentSoft : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        big,
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          color: isRest
                              ? AppColors.accentDark
                              : AppColors.primaryDark,
                        ),
                      ),
                    ),
                    if (isRest || _r.paused)
                      Text(
                        _mmss(_r.remaining),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textSoft,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: _r.togglePause,
                      child: Text(
                        _r.paused ? 'Дальше' : 'Пауза',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        foregroundColor: AppColors.primary,
                        side: const BorderSide(
                          color: AppColors.primaryLine,
                          width: 1.5,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: _r.skip,
                      child: Text(
                        isRest ? 'Без отдыха' : 'Пропустить',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _confirmExit,
                child: const Text(
                  'Закончить тренировку',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              if (_r.next != null && !isRest)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Дальше: ${_r.next!.exercise!.title}',
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSoft,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summary() {
    final s = _r.toSession();
    final m = (s.activeSec / 60).round();
    final head = s.finishedEarly
        ? 'Закончил раньше'
        : (s.skippedCount > 0 ? 'Готово, с пропусками' : 'Тренировка сделана');
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.primaryLine, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  head,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.activeSec == 0
                      ? 'Ничего не успел сделать, в журнал не записываю.'
                      : '$m мин в движении, ~$_loggedKcal ккал. '
                          'Сделано упражнений: ${s.completedCount} из ${s.logs.length}'
                          '${s.skippedCount > 0 ? ', пропущено ${s.skippedCount}' : ''}'
                          '${s.pausesCount > 0 ? ', пауз ${s.pausesCount}' : ''}.',
                  style: const TextStyle(fontSize: 16, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          for (final l in s.logs)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border, width: 1.5),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      l.name,
                      style: const TextStyle(
                        fontSize: 14,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    switch (l.status) {
                      'completed' => 'сделано',
                      'skipped' => 'пропущено',
                      'stopped_early' => 'не до конца',
                      _ => 'не начато',
                    },
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: l.status == 'completed'
                          ? AppColors.mint
                          : AppColors.textSoft,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: () => Navigator.pop(context),
            child: const Text(
              'Закрыть',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
