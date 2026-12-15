import 'package:drift/drift.dart';

import 'package:weightloss/data/db/app_database.dart';
import 'package:weightloss/domain/workouts/workout_log.dart';

/// Блок [ИСТОРИЯ ЗА ВСЁ ВРЕМЯ] для Fitty: сжатая сводка питания и тренировок
/// с самого первого дня. Считает код, модель получает только готовые факты.
/// Свежие недели идут подробно, старые сжимаются до месяцев, поэтому размер
/// блока ограничен, сколько бы ни прошло времени.
class HistoryBlock {
  HistoryBlock(this._db, this._workouts, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final WorkoutLog _workouts;
  final DateTime Function() _clock;

  static const _weeksDetailed = 8;
  static const _maxMonths = 24;
  static const _maxChars = 3600;

  static DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
  static DateTime _monday(DateTime t) =>
      _day(t).subtract(Duration(days: t.weekday - 1));
  static String _d(DateTime t) =>
      '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}';
  static String _m(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}';

  Future<String> build() async {
    final now = _clock();
    final b = StringBuffer('[ИСТОРИЯ ЗА ВСЁ ВРЕМЯ] (факты, посчитаны кодом)\n');
    await _food(b, now);
    await _training(b, now);
    var s = b.toString().trimRight();
    if (s.length > _maxChars) {
      s = '${s.substring(0, _maxChars).trimRight()}…';
    }
    return s;
  }

  Future<void> _food(StringBuffer b, DateTime now) async {
    final rows = await (_db.select(
      _db.diaryEntries,
    )..orderBy([(t) => OrderingTerm.asc(t.eatenAt)])).get();
    if (rows.isEmpty) {
      b.writeln('Питание: записей в дневнике ещё нет.');
      return;
    }
    // день -> ккал, число приёмов, срывы
    final perDay = <DateTime, _Day>{};
    for (final r in rows) {
      final d = perDay.putIfAbsent(_day(r.eatenAt), _Day.new);
      d.kcal += r.kcal ?? 0;
      d.items++;
      if (r.offPlan) d.off++;
    }
    final first = perDay.keys.reduce((a, c) => a.isBefore(c) ? a : c);
    final spanDays = _day(now).difference(first).inDays + 1;
    final totalKcal = perDay.values.fold<int>(0, (s, d) => s + d.kcal);
    final offTotal = perDay.values.fold<int>(0, (s, d) => s + d.off);
    b.writeln(
      'Питание: дневник с ${_d(first)}.${first.year}, записи в '
      '${perDay.length} из $spanDays дней, всего ${rows.length} записей, '
      'в среднем ${(totalKcal / perDay.length).round()} ккал в день записи, '
      'вне плана: $offTotal.',
    );

    // Рацион: что в итоге случилось с пунктами плана.
    final plan = await _db.select(_db.mealPlanItems).get();
    if (plan.isNotEmpty) {
      final eaten = plan.where((p) => p.status == 'eaten').length;
      final skipped = plan.where((p) => p.status == 'skipped').length;
      final replaced = plan.where((p) => p.status == 'replaced').length;
      b.writeln(
        'Рацион за всё время: пунктов ${plan.length}, съедено $eaten, '
        'пропущено $skipped, заменено $replaced.',
      );
    }

    final thisMon = _monday(now);
    final weekStart = thisMon.subtract(const Duration(days: 7 * (_weeksDetailed - 1)));
    b.writeln('Питание по неделям (дней с записями, средние ккал в такие дни):');
    for (var i = 0; i < _weeksDetailed; i++) {
      final from = weekStart.add(Duration(days: 7 * i));
      final days = [
        for (final e in perDay.entries)
          if (!e.key.isBefore(from) &&
              e.key.isBefore(from.add(const Duration(days: 7))))
            e.value,
      ];
      if (days.isEmpty) {
        if (from.isBefore(first) && !_sameWeek(from, first)) continue;
        b.writeln('- ${_d(from)}: записей нет');
        continue;
      }
      final kcal = days.fold<int>(0, (s, d) => s + d.kcal) ~/ days.length;
      b.writeln('- ${_d(from)}: ${days.length}/7 дн., ~$kcal ккал');
    }
    final months = <String, List<_Day>>{};
    for (final e in perDay.entries) {
      if (e.key.isBefore(weekStart)) {
        months.putIfAbsent(_m(e.key), () => []).add(e.value);
      }
    }
    if (months.isNotEmpty) {
      final keys = months.keys.toList()..sort();
      final shown = keys.length > _maxMonths
          ? keys.sublist(keys.length - _maxMonths)
          : keys;
      b.writeln('Раньше, по месяцам:');
      for (final k in shown) {
        final days = months[k]!;
        final kcal = days.fold<int>(0, (s, d) => s + d.kcal) ~/ days.length;
        b.writeln('- $k: ${days.length} дн. с записями, ~$kcal ккал');
      }
    }
  }

  static bool _sameWeek(DateTime a, DateTime b) => _monday(a) == _monday(b);

  Future<void> _training(StringBuffer b, DateTime now) async {
    final list = await _workouts.all();
    final plans = await _db.select(_db.workouts).get();
    if (list.isEmpty && plans.isEmpty) {
      b.writeln('Тренировки: в журнале пока ничего нет.');
      return;
    }
    if (list.isNotEmpty) {
      final first = list.last.date;
      final min = list.fold<int>(0, (s, e) => s + e.minutes);
      final kcal = list.fold<int>(0, (s, e) => s + e.kcal);
      final days = list.map((e) => _day(e.date)).toSet().length;
      b.writeln(
        'Тренировки: журнал с ${_d(first)}.${first.year}, всего ${list.length} '
        'за $days дн., $min мин, ~$kcal ккал, из них оборвано раньше времени: '
        '${list.where((e) => e.finishedEarly).length}.',
      );
    }
    if (plans.isNotEmpty) {
      final done = plans.where((p) => p.status == 'done').length;
      final today = _day(now);
      final skipped = plans
          .where(
            (p) =>
                p.status == 'skipped' ||
                (p.status == 'planned' &&
                    p.scheduledAt != null &&
                    p.scheduledAt!.isBefore(today)),
          )
          .length;
      b.writeln(
        'Планы тренировок за всё время: составлено ${plans.length}, '
        'выполнено $done, не выполнено $skipped.',
      );
    }

    // По упражнениям: сколько раз делал и сколько пропустил.
    final done = <String, int>{};
    final skipped = <String, int>{};
    final stopped = <String, int>{};
    for (final e in list) {
      final s = e.session;
      if (s == null) continue;
      for (final l in s.logs) {
        switch (l.status) {
          case 'completed':
            done[l.name] = (done[l.name] ?? 0) + 1;
          case 'skipped':
            skipped[l.name] = (skipped[l.name] ?? 0) + 1;
          case 'stopped_early':
          case 'not_started':
            stopped[l.name] = (stopped[l.name] ?? 0) + 1;
        }
      }
    }
    String top(Map<String, int> m) {
      final es = m.entries.toList()..sort((a, c) => c.value.compareTo(a.value));
      return es
          .take(5)
          .map((e) => '${_short(e.key)} ×${e.value}')
          .join('; ');
    }

    if (done.isNotEmpty) b.writeln('Чаще всего делает: ${top(done)}.');
    if (skipped.isNotEmpty) b.writeln('Чаще всего пропускает: ${top(skipped)}.');
    if (stopped.isNotEmpty) {
      b.writeln('Часто не доделывает или не доходит: ${top(stopped)}.');
    }

    // По неделям.
    final thisMon = _monday(now);
    final weekStart = thisMon.subtract(const Duration(days: 7 * (_weeksDetailed - 1)));
    b.writeln('Тренировки по неделям (число, минуты, ккал):');
    for (var i = 0; i < _weeksDetailed; i++) {
      final from = weekStart.add(Duration(days: 7 * i));
      final to = from.add(const Duration(days: 7));
      final w = [
        for (final e in list)
          if (!e.date.isBefore(from) && e.date.isBefore(to)) e,
      ];
      if (w.isEmpty && from.isBefore(_monday(list.isEmpty ? now : list.last.date))) {
        continue;
      }
      b.writeln(
        w.isEmpty
            ? '- ${_d(from)}: не тренировался'
            : '- ${_d(from)}: ${w.length} трен., '
                  '${w.fold<int>(0, (s, e) => s + e.minutes)} мин, '
                  '~${w.fold<int>(0, (s, e) => s + e.kcal)} ккал',
      );
    }
    final months = <String, List<WorkoutEntry>>{};
    for (final e in list) {
      if (e.date.isBefore(weekStart)) {
        months.putIfAbsent(_m(e.date), () => []).add(e);
      }
    }
    if (months.isNotEmpty) {
      final keys = months.keys.toList()..sort();
      final shown = keys.length > _maxMonths
          ? keys.sublist(keys.length - _maxMonths)
          : keys;
      b.writeln('Раньше, по месяцам:');
      for (final k in shown) {
        final w = months[k]!;
        b.writeln(
          '- $k: ${w.length} трен., '
          '${w.fold<int>(0, (s, e) => s + e.minutes)} мин',
        );
      }
    }

    // Последние сценарии подробно.
    final withScript = list.where((e) => e.session != null).take(3).toList();
    if (withScript.isNotEmpty) {
      b.writeln('Последние тренировки по шагам:');
      for (final e in withScript) {
        final s = e.session!;
        final steps = s.logs
            .map((l) => '${_short(l.name)} [${_st(l.status)}'
                '${l.actualSec > 0 ? ' ${l.actualSec.round()}с' : ''}]')
            .join(', ');
        b.writeln(
          '- ${_d(e.date)} «${e.title}»'
          '${e.finishedEarly ? ' (оборвана)' : ''}: $steps',
        );
      }
    }
  }

  static String _st(String s) => switch (s) {
    'completed' => 'сделано',
    'skipped' => 'пропущено',
    'stopped_early' => 'не доделано',
    _ => 'не начато',
  };

  static String _short(String s) {
    final i = s.indexOf(':');
    final t = i > 0 && i < 40 ? s.substring(0, i) : s;
    return t.length > 48 ? '${t.substring(0, 47)}…' : t;
  }
}

class _Day {
  int kcal = 0;
  int items = 0;
  int off = 0;
}
