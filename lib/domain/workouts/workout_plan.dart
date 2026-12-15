import 'dart:convert';

import 'package:drift/drift.dart' hide Column;
import 'package:flutter/foundation.dart';

import 'package:weightloss/data/db/app_database.dart';
import 'package:weightloss/domain/actions/action_dispatcher.dart';
import 'package:weightloss/domain/settings/settings_repository.dart';
import 'package:weightloss/domain/workouts/exercise_catalog.dart';

/// Пауза между упражнениями, сек. Короткая: люди 40+ не любят ждать,
/// но и дыхание перевести надо.
const int kRestSec = 20;

class PlannedExercise {
  const PlannedExercise(this.id, this.seconds);
  final String id;
  final int seconds;

  Exercise? get exercise => ExerciseCatalog.byId(id);

  Map<String, dynamic> toJson() => {'id': id, 'sec': seconds};
}

/// Тренировка на день: упорядоченный список упражнений из каталога.
class WorkoutPlan {
  const WorkoutPlan({
    required this.date,
    required this.title,
    required this.items,
    this.doneAt,
  });

  final DateTime date;
  final String title;
  final List<PlannedExercise> items;
  final DateTime? doneAt;

  bool get done => doneAt != null;

  int get activeSec => items.fold(0, (s, e) => s + e.seconds);
  int get totalSec =>
      activeSec + (items.isEmpty ? 0 : (items.length - 1) * kRestSec);

  int get minutes => (totalSec / 60).round();

  /// Примерный расход по середине диапазона ккал/мин каждого упражнения.
  int get kcal {
    var k = 0.0;
    for (final i in items) {
      final e = i.exercise;
      if (e != null) k += e.kcalPerMin * i.seconds / 60;
    }
    return k.round();
  }

  WorkoutPlan copyWith({
    String? title,
    List<PlannedExercise>? items,
    DateTime? doneAt,
    bool clearDone = false,
  }) => WorkoutPlan(
    date: date,
    title: title ?? this.title,
    items: items ?? this.items,
    doneAt: clearDone ? null : (doneAt ?? this.doneAt),
  );

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  String toJson() => jsonEncode({
    'date': dayKey(date),
    'title': title,
    'items': [for (final i in items) i.toJson()],
    if (doneAt != null) 'doneAt': doneAt!.toIso8601String(),
  });

  static WorkoutPlan? fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return null;
      final date = DateTime.tryParse('${m['date']}');
      if (date == null) return null;
      final items = <PlannedExercise>[
        for (final i in (m['items'] as List? ?? const []))
          if (i is Map &&
              ExerciseCatalog.byId('${i['id']}') != null &&
              i['sec'] is num)
            PlannedExercise('${i['id']}', (i['sec'] as num).round()),
      ];
      if (items.isEmpty) return null;
      return WorkoutPlan(
        date: DateTime(date.year, date.month, date.day),
        title: '${m['title'] ?? 'Тренировка'}',
        items: items,
        doneAt: DateTime.tryParse('${m['doneAt']}'),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Проверка упражнений по самочувствию. Код не пускает в план то, что
/// человеку нельзя при его болях: решение не отдано одной модели.
class ExerciseSafety {
  const ExerciseSafety._();

  static const _groups = <String, List<String>>{
    'колени': ['колен'],
    'поясница': ['поясниц', 'поясничн', 'спин'],
    'плечи': ['плеч'],
    'тазобедренные суставы': ['тазобедр', 'тазов'],
    'стопы и голеностоп': ['стоп', 'голеностоп', 'щиколот', 'ступн', 'лодыж'],
    'головокружение': ['головокруж', 'равновеси', 'давлени'],
  };

  /// Какие области тела упомянуты в тексте.
  static Set<String> groups(String text) {
    final t = text.toLowerCase();
    return {
      for (final g in _groups.entries)
        if (g.value.any(t.contains)) g.key,
    };
  }

  static Set<String> exerciseGroups(Exercise e) =>
      groups(e.contraindications.join('; '));

  /// Области, из-за которых упражнение сейчас не подходит.
  static Set<String> conflicts(Exercise e, Set<String> blocked) =>
      exerciseGroups(e).intersection(blocked);
}

/// План из истории с итоговым статусом: planned | done | skipped.
class PlanRecord {
  const PlanRecord({required this.plan, required this.status});
  final WorkoutPlan plan;
  final String status;
}

/// Автоматическая сборка тренировки под время человека.
class WorkoutPlanner {
  const WorkoutPlanner._();

  static int midSec(Exercise e) =>
      (((e.minutesMin + e.minutesMax) / 2 * 60) / 30).round() * 30;

  static WorkoutPlan? build({
    required DateTime date,
    required int minutes,
    Set<String> blocked = const {},
    bool light = false,
  }) {
    final allowed = [
      for (final e in ExerciseCatalog.all)
        if (ExerciseSafety.conflicts(e, blocked).isEmpty) e,
    ];
    if (allowed.isEmpty) return null;
    final seed = date.day + date.month * 31;

    List<Exercise> rotated(Iterable<Exercise> src) {
      final l = src.toList();
      if (l.isEmpty) return l;
      final k = seed % l.length;
      return [...l.sublist(k), ...l.sublist(0, k)];
    }

    final warms = rotated(allowed.where((e) => e.role == ExerciseRole.warmup));
    final cools = rotated(
      allowed.where((e) => e.role == ExerciseRole.cooldown),
    );
    final warm = warms.isEmpty ? null : warms.first;
    final cool = cools.isEmpty ? null : cools.first;
    final pool = rotated(
      allowed.where((e) {
        if (e == warm || e == cool) return false;
        return light ? e.intensity == 'низкая' : e.role == ExerciseRole.main;
      }),
    );

    final budget = minutes.clamp(5, 120) * 60;
    final mains = <PlannedExercise>[];
    final head = warm == null ? null : PlannedExercise(warm.id, midSec(warm));
    final tail = cool == null ? null : PlannedExercise(cool.id, midSec(cool));
    var used = (head?.seconds ?? 0) + (tail?.seconds ?? 0);
    var count = (head == null ? 0 : 1) + (tail == null ? 0 : 1);
    int withRests(int n) => n <= 1 ? 0 : (n - 1) * kRestSec;

    for (final e in pool) {
      final mid = midSec(e);
      final min = (e.minutesMin * 60);
      final sec = [mid, min].firstWhere(
        (s) => used + s + withRests(count + 1) <= budget,
        orElse: () => 0,
      );
      if (sec == 0) continue;
      mains.add(PlannedExercise(e.id, sec));
      used += sec;
      count++;
    }

    final list = <PlannedExercise>[
      if (head != null) head,
      ...mains,
      if (tail != null) tail,
    ];
    if (list.isEmpty) return null;

    // Остаток времени раздаём упражнениям по 30 секунд, но не выше максимума.
    var left =
        budget -
        list.fold<int>(0, (s, i) => s + i.seconds) -
        withRests(list.length);
    var guard = 0;
    while (left >= 30 && guard++ < 200) {
      var grew = false;
      for (var i = 0; i < list.length && left >= 30; i++) {
        final e = list[i].exercise!;
        if (list[i].seconds + 30 <= e.minutesMax * 60) {
          list[i] = PlannedExercise(list[i].id, list[i].seconds + 30);
          left -= 30;
          grew = true;
        }
      }
      if (!grew) break;
    }

    final plan = WorkoutPlan(date: date, title: 'Тренировка', items: list);
    return plan.copyWith(
      title: light
          ? 'Лёгкая тренировка, ${plan.minutes} мин'
          : 'Тренировка, ${plan.minutes} мин',
    );
  }
}

/// Хранение и выдача плана тренировки. Лежит в настройках одной записью.
class WorkoutPlanService {
  WorkoutPlanService({
    required SettingsRepository settings,
    required Future<String> Function() healthText,
    required Future<int> Function() trainingMinutes,
    AppDatabase? db,
    Future<void> Function()? catalogReady,
    DateTime Function()? clock,
  }) : _db = db,
       _catalogReady = catalogReady,
       _settings = settings,
       _healthText = healthText,
       _trainingMinutes = trainingMinutes,
       _clock = clock ?? DateTime.now;

  final AppDatabase? _db;

  /// Ждёт загрузки своих упражнений: без них планы потеряют часть состава.
  final Future<void> Function()? _catalogReady;
  final SettingsRepository _settings;
  final Future<String> Function() _healthText;
  final Future<int> Function() _trainingMinutes;
  final DateTime Function() _clock;

  /// Меняется при любом изменении плана: на него подписан экран.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  DateTime get _today {
    final n = _clock();
    return DateTime(n.year, n.month, n.day);
  }

  /// Текущий план. План за прошедший день не показываем.
  Future<WorkoutPlan?> current() async {
    await _catalogReady?.call();
    final p = WorkoutPlan.fromJson(
      await _settings.get(SettingKeys.workoutPlan),
    );
    if (p == null) return null;
    if (p.date.isBefore(_today)) {
      // План остался в прошлом: в архиве он навсегда, статус по итогу дня.
      await _archive(p, closed: true);
      return null;
    }
    return p;
  }

  /// Запись плана в историю (таблица workouts). Один день — одна запись,
  /// последний вариант плана на этот день. Ничего не удаляется.
  Future<void> _archive(WorkoutPlan p, {bool closed = false}) async {
    final db = _db;
    if (db == null) return;
    try {
      final from = DateTime(p.date.year, p.date.month, p.date.day);
      final to = from.add(const Duration(days: 1));
      final rows =
          await (db.select(db.workouts)
                ..where(
                  (w) =>
                      w.scheduledAt.isBiggerOrEqualValue(from) &
                      w.scheduledAt.isSmallerThanValue(to),
                )
                ..orderBy([(w) => OrderingTerm.desc(w.id)])
                ..limit(1))
              .get();
      final status = p.done ? 'done' : (closed ? 'skipped' : 'planned');
      if (rows.isEmpty) {
        await db
            .into(db.workouts)
            .insert(
              WorkoutsCompanion.insert(
                createdAt: _clock(),
                scheduledAt: Value(from),
                title: p.title,
                planJson: Value(p.toJson()),
                status: Value(status),
              ),
            );
      } else {
        final r = rows.first;
        // Выполненный план не понижаем до «пропущен».
        final st = r.status == 'done' ? 'done' : status;
        await (db.update(db.workouts)..where((w) => w.id.equals(r.id))).write(
          WorkoutsCompanion(
            title: Value(p.title),
            planJson: Value(p.toJson()),
            status: Value(st),
          ),
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('plan archive error: $e');
    }
  }

  /// Все планы за всё время (свежие сверху): дата, название, состав, статус.
  Future<List<PlanRecord>> history({int limit = 100000}) async {
    final db = _db;
    if (db == null) return const [];
    await _catalogReady?.call();
    final rows =
        await (db.select(db.workouts)
              ..orderBy([(w) => OrderingTerm.desc(w.scheduledAt)])
              ..limit(limit))
            .get();
    return [
      for (final r in rows)
        if (WorkoutPlan.fromJson(r.planJson) case final p?)
          PlanRecord(
            plan: p,
            status: r.status == 'planned' && p.date.isBefore(_today)
                ? 'skipped'
                : r.status,
          ),
    ];
  }

  Future<Set<String>> blockedGroups() async =>
      ExerciseSafety.groups(await _healthText());

  Future<int> defaultMinutes() => _trainingMinutes();

  Future<void> save(WorkoutPlan plan) async {
    await _settings.set(SettingKeys.workoutPlan, plan.toJson());
    await _archive(plan);
    revision.value++;
  }

  Future<void> clear() async {
    await _catalogReady?.call();
    final cur = WorkoutPlan.fromJson(
      await _settings.get(SettingKeys.workoutPlan),
    );
    // Убранный план остаётся в истории как несделанный.
    if (cur != null && !cur.done) await _archive(cur, closed: true);
    await _settings.remove(SettingKeys.workoutPlan);
    revision.value++;
  }

  Future<void> markDone() async {
    final p = await current();
    if (p == null) return;
    await save(p.copyWith(doneAt: _clock()));
  }

  /// Автосборка под время из профиля и самочувствие. null: подходящего нет.
  Future<WorkoutPlan?> auto({int? minutes, bool light = false}) async {
    final m = minutes ?? await _trainingMinutes();
    return WorkoutPlanner.build(
      date: _today,
      minutes: m,
      blocked: await blockedGroups(),
      light: light,
    );
  }

  /// Добавить упражнение в план на сегодня (план создаётся, если его нет).
  /// Возвращает текст-причину, если не получилось.
  Future<String?> addExercise(String id) async {
    final e = ExerciseCatalog.byId(id);
    if (e == null) return 'Такого упражнения нет';
    final bad = ExerciseSafety.conflicts(e, await blockedGroups());
    if (bad.isNotEmpty) {
      return 'Не подходит при твоих ограничениях: ${bad.join(', ')}';
    }
    final cur = await current();
    final item = PlannedExercise(e.id, WorkoutPlanner.midSec(e));
    final base = cur != null && !cur.done
        ? cur
        : WorkoutPlan(date: _today, title: 'Моя тренировка', items: const []);
    final items = _ordered([...base.items, item]);
    final next = base.copyWith(items: items);
    await save(
      next.copyWith(title: base.items.isEmpty ? 'Моя тренировка' : base.title),
    );
    return null;
  }

  Future<void> removeAt(int index) async {
    final cur = await current();
    if (cur == null || index < 0 || index >= cur.items.length) return;
    final items = [...cur.items]..removeAt(index);
    if (items.isEmpty) {
      await clear();
    } else {
      await save(cur.copyWith(items: items));
    }
  }

  /// Разминка в начало, заминка в конец, внутри порядок сохраняется.
  static List<PlannedExercise> _ordered(List<PlannedExercise> src) {
    final idx = <PlannedExercise, int>{
      for (var i = 0; i < src.length; i++) src[i]: i,
    };
    final l = [...src];
    l.sort((a, b) {
      final ra = ExerciseCatalog.roleOrder(a.exercise!.role);
      final rb = ExerciseCatalog.roleOrder(b.exercise!.role);
      return ra != rb ? ra.compareTo(rb) : idx[a]!.compareTo(idx[b]!);
    });
    return l;
  }

  static List<PlannedExercise> ordered(List<PlannedExercise> src) =>
      _ordered(src);

  /// Блок [ПЛАН ТРЕНИРОВКИ] для Fitty.
  Future<String> block() async {
    final b = StringBuffer('[ПЛАН ТРЕНИРОВКИ]\n');
    final p = await current();
    if (p == null) {
      b.writeln('Плана тренировки на сегодня нет.');
    } else {
      final when = p.date == _today ? 'сегодня' : WorkoutPlan.dayKey(p.date);
      b.writeln(
        'План на $when: «${p.title}», ${p.items.length} упр., '
        '~${p.minutes} мин, ~${p.kcal} ккал. Состав: '
        '${p.items.map((i) => '${i.id} (${(i.seconds / 60).toStringAsFixed(i.seconds % 60 == 0 ? 0 : 1)} мин)').join(', ')}. '
        'Статус: ${p.done ? 'выполнен' : 'ещё не выполнен'}.',
      );
    }
    final blocked = await blockedGroups();
    b.write(
      'Время на тренировку по профилю: ${await _trainingMinutes()} мин. ',
    );
    if (blocked.isEmpty) {
      b.writeln('Ограничений по самочувствию в памяти нет.');
    } else {
      b.writeln(
        'Из памяти ограничения: ${blocked.join(', ')}. '
        'Упражнения с противопоказанием по этим зонам код не пропустит.',
      );
    }
    return b.toString().trimRight();
  }
}

/// plan_workout:
/// {"type":"plan_workout","op":"create","title":"...","date":"2026-03-10",
///  "exercises":[{"id":"v1_1","minutes":3}],"minutes":20,"light":true}
/// без "exercises" код соберёт тренировку сам; "op":"clear" убирает план.
class PlanWorkoutHandler extends ActionHandler {
  PlanWorkoutHandler(this._svc);
  final WorkoutPlanService _svc;

  @override
  String get type => 'plan_workout';

  @override
  Future<String?> handle(Map<String, dynamic> data, DispatchContext ctx) async {
    final op = '${data['op'] ?? 'create'}';
    if (op == 'clear') {
      await _svc.clear();
      return 'Убрал план тренировки';
    }
    final today = DateTime(ctx.now.year, ctx.now.month, ctx.now.day);
    var date = today;
    final d = DateTime.tryParse('${data['date'] ?? ''}');
    if (d != null) {
      final dd = DateTime(d.year, d.month, d.day);
      if (!dd.isBefore(today) && dd.difference(today).inDays <= 14) date = dd;
    }
    final blocked = await _svc.blockedGroups();
    final dropped = <String>[];
    final items = <PlannedExercise>[];
    final raw = data['exercises'];
    if (raw is List) {
      for (final r in raw) {
        final id = r is Map ? '${r['id']}' : '$r';
        final e = ExerciseCatalog.byId(id);
        if (e == null) continue;
        if (items.any((i) => i.id == e.id)) continue;
        final bad = ExerciseSafety.conflicts(e, blocked);
        if (bad.isNotEmpty) {
          dropped.add('${e.id} (${bad.join(', ')})');
          continue;
        }
        var sec = WorkoutPlanner.midSec(e);
        if (r is Map) {
          final m = r['minutes'] ?? r['min'];
          final s = r['seconds'] ?? r['sec'];
          if (s is num) {
            sec = s.round();
          } else if (m is num) {
            sec = (m * 60).round();
          }
        }
        sec = sec.clamp(e.minutesMin * 60, e.minutesMax * 60);
        items.add(PlannedExercise(e.id, sec));
      }
    }

    WorkoutPlan? plan;
    final title = '${data['title'] ?? ''}'.trim();
    if (items.isNotEmpty) {
      final ord = WorkoutPlanService.ordered(items);
      final tmp = WorkoutPlan(date: date, title: 'Тренировка', items: ord);
      plan = tmp.copyWith(
        title: title.isEmpty ? 'Тренировка, ${tmp.minutes} мин' : title,
      );
    } else {
      final mRaw = data['minutes'];
      final minutes = mRaw is num && mRaw > 0 ? mRaw.round() : null;
      final auto = WorkoutPlanner.build(
        date: date,
        minutes: minutes ?? await _svc.defaultMinutes(),
        blocked: blocked,
        light: data['light'] == true,
      );
      if (auto != null && title.isNotEmpty) {
        plan = auto.copyWith(title: title);
      } else {
        plan = auto;
      }
    }
    if (plan == null) {
      return 'Подходящих упражнений при твоём самочувствии нет, лучше отдохнуть';
    }
    await _svc.save(plan);
    final line = StringBuffer(
      'Составил тренировку: ${plan.items.length} упр., '
      '~${plan.minutes} мин, ~${plan.kcal} ккал. Она на вкладке «Тренировки»',
    );
    if (dropped.isNotEmpty) {
      line.write('. Убрал из-за самочувствия: ${dropped.join(', ')}');
    }
    return line.toString();
  }
}
