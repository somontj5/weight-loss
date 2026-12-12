import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:weightloss/domain/workouts/workout_log.dart';
import 'package:weightloss/ui/nav.dart';
import 'package:weightloss/ui/providers/app_state.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

/// Журнал тренировок. Человек занимается по видео на YouTube и рассказывает
/// Fitty; тренировки записываются сами. Здесь их можно посмотреть,
/// добавить вручную или удалить.
class WorkoutLogScreen extends StatefulWidget {
  const WorkoutLogScreen({super.key});

  @override
  State<WorkoutLogScreen> createState() => _WorkoutLogScreenState();
}

class _WorkoutLogScreenState extends State<WorkoutLogScreen> {
  List<WorkoutEntry> _list = const [];
  WorkoutLog? _log;

  @override
  void initState() {
    super.initState();
    homeTab.addListener(_onTab);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _log = context.read<AppState>().deps.workoutLog;
      _log!.revision.addListener(_load);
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
    super.dispose();
  }

  Future<void> _load() async {
    final l = _log;
    if (l == null) return;
    final list = await l.recent(limit: 100);
    if (mounted) setState(() => _list = list);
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
                  'Занимайся по любому видео на YouTube, а потом расскажи Fitty в чате: сколько минут и что делал(а). Он сам всё запишет.',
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
          for (final e in _list)
            Dismissible(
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
              onDismissed: (_) => _log?.remove(e.id),
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border, width: 1.5),
                ),
                child: Row(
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
                            _dayLabel(e.date),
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
              ),
            ),
        ],
      ),
    );
  }
}
