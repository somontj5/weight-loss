/// Один день в ленте курса.
class DayMark {
  const DayMark({
    required this.date,
    required this.done,
    required this.isToday,
    required this.missed,
  });

  final DateTime date;

  /// В этот день есть хотя бы одна запись еды.
  final bool done;
  final bool isToday;

  /// Пропущенный день: прошёл, записей нет, а человек уже вёл рацион.
  /// Про такой день можно рассказать Fitty, и он засчитается.
  final bool missed;
}

/// Состояние «курса»: сколько дней человек подряд вёл рацион.
class StreakState {
  const StreakState({
    required this.current,
    required this.best,
    required this.todayDone,
    required this.week,
    required this.missedDays,
    required this.total,
  });

  /// Текущая серия. Если сегодня записей ещё нет, считается до вчера:
  /// курс не рвётся до конца дня.
  final int current;
  final int best;
  final bool todayDone;

  /// Последние 7 дней, от старых к сегодняшнему.
  final List<DayMark> week;

  /// Пропущенные дни за последние [StreakCalc.lookbackDays] дней
  /// (от свежих к старым).
  final List<DateTime> missedDays;

  /// Всего дней с записями.
  final int total;

  bool get hasMissed => missedDays.isNotEmpty;

  /// Курс под угрозой: серия есть, а сегодня записей пока нет.
  bool get atRisk => current > 0 && !todayDone;

  static const empty = StreakState(
    current: 0,
    best: 0,
    todayDone: false,
    week: [],
    missedDays: [],
    total: 0,
  );
}

/// Чистая логика, без базы: легко проверять тестами.
class StreakCalc {
  /// Как далеко назад ищем пропущенные дни, о которых можно рассказать.
  static const lookbackDays = 14;

  static DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  static StreakState compute(
    Set<DateTime> doneDays,
    DateTime now, {
    DateTime? startedAt,
  }) {
    final today = dayOf(now);
    final done = {for (final d in doneDays) dayOf(d)};
    final todayDone = done.contains(today);

    // Серия: считаем назад от сегодня (если записано) или от вчера.
    var cursor = todayDone ? today : today.subtract(const Duration(days: 1));
    var current = 0;
    while (done.contains(cursor)) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // Лучшая серия за всё время.
    final sorted = done.toList()..sort();
    var best = 0;
    var run = 0;
    DateTime? prev;
    for (final d in sorted) {
      if (prev != null && d.difference(prev).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      if (run > best) best = run;
      prev = d;
    }

    // Начало пути: самая ранняя запись или регистрация.
    DateTime? start = sorted.isEmpty ? null : sorted.first;
    if (startedAt != null) {
      final s = dayOf(startedAt);
      if (start == null || s.isBefore(start)) start = s;
    }

    bool isMissed(DateTime d) =>
        d.isBefore(today) &&
        !done.contains(d) &&
        start != null &&
        !d.isBefore(start);

    final week = <DayMark>[
      for (var i = 6; i >= 0; i--)
        () {
          final d = today.subtract(Duration(days: i));
          return DayMark(
            date: d,
            done: done.contains(d),
            isToday: i == 0,
            missed: isMissed(d),
          );
        }(),
    ];

    final missed = <DateTime>[
      for (var i = 1; i <= lookbackDays; i++)
        if (isMissed(today.subtract(Duration(days: i))))
          today.subtract(Duration(days: i)),
    ];

    return StreakState(
      current: current,
      best: best < current ? current : best,
      todayDone: todayDone,
      week: week,
      missedDays: missed,
      total: done.length,
    );
  }

  /// «день / дня / дней».
  static String daysWord(int n) {
    final m100 = n % 100;
    final m10 = n % 10;
    if (m100 >= 11 && m100 <= 14) return 'дней';
    if (m10 == 1) return 'день';
    if (m10 >= 2 && m10 <= 4) return 'дня';
    return 'дней';
  }
}
