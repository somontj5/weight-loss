import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:weightloss/domain/workouts/custom_exercises.dart';
import 'package:weightloss/domain/workouts/exercise_catalog.dart';
import 'package:weightloss/models/workout_session.dart';
import 'package:weightloss/ui/screens/custom_exercise_screen.dart';
import 'package:weightloss/domain/workouts/workout_log.dart';
import 'package:weightloss/domain/workouts/workout_plan.dart';
import 'package:weightloss/ui/screens/exercise_sheet.dart';
import 'package:weightloss/ui/screens/workout_player_screen.dart';
import 'package:weightloss/ui/widgets/exercise_video.dart';
import 'package:weightloss/ui/nav.dart';
import 'package:weightloss/ui/providers/app_state.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

/// Вкладка «Тренировки»: план на сегодня, каталог упражнений с видео и
/// журнал. План составляет Fitty в чате или человек сам из каталога.
class WorkoutLogScreen extends StatefulWidget {
  const WorkoutLogScreen({super.key});

  @override
  State<WorkoutLogScreen> createState() => _WorkoutLogScreenState();
}

class _WorkoutLogScreenState extends State<WorkoutLogScreen> {
  List<WorkoutEntry> _list = const [];
  WorkoutLog? _log;
  WorkoutPlanService? _plans;
  WorkoutPlan? _plan;
  Set<String> _blocked = const {};
  List<PlanRecord> _history = const [];
  CustomExerciseService? _custom;
  int _shown = 30;
  final Set<int> _open = {};

  @override
  void initState() {
    super.initState();
    homeTab.addListener(_onTab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final deps = context.read<AppState>().deps;
      _log = deps.workoutLog;
      _plans = deps.workoutPlan;
      _log!.revision.addListener(_load);
      _plans!.revision.addListener(_load);
      _custom = deps.customExercises;
      _custom!.revision.addListener(_load);
      _load();
    });
  }

  void _onTab() {
    if (homeTab.value == 1) _load();
  }

  @override
  void dispose() {
    homeTab.removeListener(_onTab);
    _log?.revision.removeListener(_load);
    _plans?.revision.removeListener(_load);
    _custom?.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final l = _log;
    if (l == null) return;
    // Журнал за всё время, без обрезки: на экране он листается порциями.
    final list = await l.all();
    final plan = await _plans?.current();
    final blocked = await _plans?.blockedGroups() ?? const <String>{};
    final history = await _plans?.history(limit: 200) ?? const <PlanRecord>[];
    if (mounted) {
      setState(() {
        _list = list;
        _plan = plan;
        _blocked = blocked;
        _history = history;
      });
    }
  }

  Future<void> _openExercise(Exercise e) async {
    final svc = _plans;
    if (svc == null) return;
    final inPlan = _plan?.items.any((i) => i.id == e.id) ?? false;
    final bad = ExerciseSafety.conflicts(e, _blocked);
    final add = await showExerciseSheet(
      context,
      e,
      inPlan: inPlan && !(_plan?.done ?? false),
      blockedNote: bad.isEmpty
          ? null
          : 'Сейчас не подходит: ты писал(а) про ${bad.join(', ')}.',
    );
    if (add == 'edit') {
      await _editCustom(e);
    } else if (add == 'delete') {
      await _deleteCustom(e);
    } else if (add == 'add') {
      final err = await svc.addExercise(e.id);
      if (err != null && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(err)));
      }
    }
  }

  Future<void> _addCustom() async {
    final c = _custom;
    if (c == null) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => CustomExerciseScreen(service: c)),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Упражнение добавлено')));
    }
  }

  Future<void> _editCustom(Exercise e) async {
    final c = _custom;
    if (c == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CustomExerciseScreen(service: c, initial: e),
      ),
    );
  }

  Future<void> _deleteCustom(Exercise e) async {
    final c = _custom;
    if (c == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Удалить упражнение?'),
        content: Text(
          '«${e.title}» пропадёт из каталога вместе с видео. В журнале прошлые тренировки останутся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    // Из сегодняшнего плана убираем, чтобы не осталось «пустых» строк.
    final plan = _plan;
    if (plan != null) {
      for (var i = plan.items.length - 1; i >= 0; i--) {
        if (plan.items[i].id == e.id) await _plans?.removeAt(i);
      }
    }
    await c.remove(e.id);
  }

  Future<void> _autoPlan({bool light = false}) async {
    final svc = _plans;
    if (svc == null) return;
    final p = await svc.auto(light: light);
    if (!mounted) return;
    if (p == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Подходящих упражнений при твоём самочувствии нет'),
        ),
      );
      return;
    }
    await svc.save(p);
  }

  Future<void> _start() async {
    final plan = _plan;
    final log = _log;
    final svc = _plans;
    if (plan == null || log == null || svc == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            WorkoutPlayerScreen(plan: plan, log: log, planService: svc),
      ),
    );
    _load();
  }

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

  String _dayLabel(DateTime d) {
    final today = _day(DateTime.now());
    final diff = today.difference(_day(d)).inDays;
    if (diff == 0) return 'Сегодня';
    if (diff == 1) return 'Вчера';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year}';
  }

  Future<void> _addManual() async {
    final log = _log;
    if (log == null) return;
    final title = TextEditingController();
    final min = TextEditingController(text: '30');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Записать тренировку'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: const InputDecoration(
                labelText: 'Что делал(а)',
                hintText: 'Китайские танцы-жиросжигатели',
              ),
            ),
            TextField(
              controller: min,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Минут'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Записать'),
          ),
        ],
      ),
    );
    final m = int.tryParse(min.text.trim());
    if (ok == true && m != null && m > 0) {
      await log.add(title: title.text, minutes: m);
    }
    title.dispose();
    min.dispose();
  }

  Widget _planCard() {
    final plan = _plan;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Тренировка на сегодня',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          if (plan == null) ...[
            const Text(
              'Плана пока нет. Попроси Fitty составить тренировку под твоё время и самочувствие, собери сам из упражнений ниже или нажми «Собрать».',
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: AppColors.textSoft,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: () => _autoPlan(),
                  child: const Text(
                    'Собрать',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: () => homeTab.value = 0,
                  child: const Text(
                    'Попросить Fitty',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              plan.title,
              style: const TextStyle(
                fontSize: 20,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${plan.items.length} упр. · ~${plan.minutes} мин · ~${plan.kcal} ккал'
              '${plan.done ? ' · сделана' : ''}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.textSoft,
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < plan.items.length; i++) _planRow(plan, i),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                  ),
                  onPressed: _start,
                  child: Text(
                    plan.done ? 'Повторить' : 'Начать',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: () => _plans?.clear(),
                  child: const Text(
                    'Убрать план',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _planRow(WorkoutPlan plan, int i) {
    final item = plan.items[i];
    final e = item.exercise!;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openExercise(e),
        child: Row(
          children: [
            ExerciseThumb(exercise: e, width: 64),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    e.title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _secLabel(item.seconds),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Убрать из плана',
              onPressed: () => _plans?.removeAt(i),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      ),
    );
  }

  static String _secLabel(int s) {
    final m = s ~/ 60;
    final r = s % 60;
    if (m == 0) return '$r сек';
    return r == 0 ? '$m мин' : '$m мин $r сек';
  }

  Widget _exerciseTile(Exercise e) {
    final bad = ExerciseSafety.conflicts(e, _blocked);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _openExercise(e),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border, width: 1.5),
            ),
            child: Row(
              children: [
                ExerciseThumb(exercise: e, width: 84),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${e.role.label} · ${e.minutesLabel} · ${e.kcalLabel}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textSoft,
                        ),
                      ),
                      if (bad.isNotEmpty)
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: Text(
                            'сейчас не подходит',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _statusRu(String s) => switch (s) {
    'completed' => 'сделано',
    'skipped' => 'пропущено',
    'stopped_early' => 'не доделано',
    _ => 'не начато',
  };

  static Color _statusColor(String s) => switch (s) {
    'completed' => AppColors.mint,
    'skipped' => AppColors.danger,
    'stopped_early' => AppColors.gold,
    _ => AppColors.textSoft,
  };

  Widget _scenario(WorkoutSession s) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Сделано ${s.completedCount} из ${s.logs.length}'
            '${s.skippedCount > 0 ? ', пропущено ${s.skippedCount}' : ''}'
            '${s.pausesCount > 0 ? ', пауз ${s.pausesCount}' : ''}'
            '${s.finishedEarly ? ', закончил(а) раньше времени' : ''}',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textSoft,
            ),
          ),
          const SizedBox(height: 6),
          for (final l in s.logs)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      l.name,
                      style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${_statusRu(l.status)}'
                    '${l.actualSec > 0 ? ' · ${_secLabel(l.actualSec.round())}' : ''}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: _statusColor(l.status),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _journalItem(WorkoutEntry e) {
    final open = _open.contains(e.id);
    final s = e.session;
    return Dismissible(
      key: ValueKey('w${e.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: AppColors.danger,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      onDismissed: (_) {
        _open.remove(e.id);
        _log?.remove(e.id);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border, width: 1.5),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: s == null
              ? null
              : () => setState(() {
                  open ? _open.remove(e.id) : _open.add(e.id);
                }),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.fitness_center_rounded,
                      color: AppColors.primary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_dayLabel(e.date)}'
                            '${e.finishedEarly ? ' · оборвана' : ''}'
                            '${s != null ? (open ? ' · свернуть' : ' · по шагам') : ''}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.textSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${e.minutes} мин',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        Text(
                          '~${e.kcal} ккал',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSoft,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (open && s != null) _scenario(s),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _historyItem(PlanRecord r) {
    final done = r.status == 'done';
    final late = r.status == 'skipped';
    final label = done ? 'сделан' : (late ? 'не сделан' : 'ещё впереди');
    final color = done
        ? AppColors.mint
        : (late ? AppColors.danger : AppColors.textSoft);
    final names = r.plan.items
        .map((i) => i.exercise?.title.split(':').first ?? i.id)
        .join(', ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_dayLabel(r.plan.date)} · ${r.plan.title}',
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            names,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.textSoft,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = _day(DateTime.now());
    final weekFrom = today.subtract(const Duration(days: 6));
    final week = _list.where((e) => !_day(e.date).isBefore(weekFrom)).toList();
    final wMin = week.fold<int>(0, (s, e) => s + e.minutes);
    final wKcal = week.fold<int>(0, (s, e) => s + e.kcal);
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        title: const Text(
          'Тренировки',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onPressed: _addManual,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Записать',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.primaryLine, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'За 7 дней',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  '${week.length} трен. · $wMin мин · ~$wKcal ккал',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primaryDark,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Тренировки из приложения пишутся сами. Если занимался(ась) где-то ещё, расскажи Fitty: сколько минут и что делал(а).',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSoft,
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () => homeTab.value = 0,
                  icon: const Icon(Icons.chat_bubble_rounded),
                  label: const Text('Рассказать Fitty'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _planCard(),
          const SizedBox(height: 18),
          const _SectionTitle('Упражнения'),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primaryLine, width: 1.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: _addCustom,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Добавить своё упражнение',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 10),
          for (final e in ExerciseCatalog.all) _exerciseTile(e),
          const SizedBox(height: 14),
          _SectionTitle('Журнал${_list.isEmpty ? '' : ' (${_list.length})'}'),
          const SizedBox(height: 8),
          if (_list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Пока тренировок нет',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSoft,
                  ),
                ),
              ),
            ),
          for (final e in _list.take(_shown)) _journalItem(e),
          if (_list.length > _shown)
            TextButton(
              onPressed: () => setState(() => _shown += 30),
              child: Text(
                'Показать ещё (осталось ${_list.length - _shown})',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          if (_history.isNotEmpty) ...[
            const SizedBox(height: 14),
            _SectionTitle('Планы по дням (${_history.length})'),
            const SizedBox(height: 4),
            const Text(
              'Что планировалось и что в итоге сделано. Здесь же видно, какие планы остались несделанными.',
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: AppColors.textSoft,
              ),
            ),
            const SizedBox(height: 8),
            for (final r in _history.take(30)) _historyItem(r),
          ],
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
  );
}
