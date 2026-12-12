import 'package:weightloss/domain/diary/diary_service.dart';
import 'package:weightloss/domain/diary/food_action.dart';
import 'package:weightloss/domain/notifications/notification_planner.dart';
import 'package:weightloss/domain/repositories/repositories.dart';
import 'package:weightloss/domain/workouts/workout_log.dart';

/// Форматирование промежутков времени для человека и для модели.
class TimeFmt {
  static String two(int v) => v.toString().padLeft(2, '0');

  static String hm(DateTime t) => '${two(t.hour)}:${two(t.minute)}';

  static String hmMin(int minutes) => '${two(minutes ~/ 60)}:${two(minutes % 60)}';

  /// «40 мин», «2 ч 15 мин», «3 ч», «2 дн.».
  static String span(Duration d) {
    if (d.isNegative) d = Duration.zero;
    final mins = d.inMinutes;
    if (mins < 1) return 'меньше минуты';
    if (mins < 60) return '$mins мин';
    if (mins < 60 * 24) {
      final h = mins ~/ 60;
      final m = mins % 60;
      return m == 0 ? '$h ч' : '$h ч $m мин';
    }
    final days = d.inDays;
    return '$days дн.';
  }

  /// Часть суток по часу.
  static String partOfDay(DateTime t) {
    final h = t.hour;
    if (h >= 5 && h < 11) return 'утро';
    if (h >= 11 && h < 17) return 'день';
    if (h >= 17 && h < 23) return 'вечер';
    return 'ночь';
  }

  static DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// «сегодня 14:20», «вчера 21:40», «12.03 09:00».
  static String when(DateTime t, DateTime now) {
    final diff = dayOf(now).difference(dayOf(t)).inDays;
    if (diff == 0) return 'сегодня ${hm(t)}';
    if (diff == 1) return 'вчера ${hm(t)}';
    return '${two(t.day)}.${two(t.month)} ${hm(t)}';
  }
}

/// Блок [ВРЕМЯ]: всё, что Fitty должен знать про часы и промежутки.
/// Считает код, модель только пересказывает и реагирует.
class TimeBlock {
  TimeBlock({
    required this.diary,
    required this.memory,
    required this.profiles,
    required this.conversation,
    this.workouts,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DiaryService diary;
  final MemoryRepository memory;
  final ProfileRepository profiles;
  final ConversationRepository conversation;
  final WorkoutLog? workouts;
  final DateTime Function() _clock;

  /// На сколько позже ожидаемого времени приём считается пропущенным.
  static const lateAfter = Duration(minutes: 60);

  /// Сколько без еды считается долгим перерывом.
  static const longGap = Duration(hours: 5);

  static const _wd = [
    'понедельник', 'вторник', 'среда', 'четверг', 'пятница', 'суббота',
    'воскресенье'
  ];

  Future<int?> _mem(String key) async =>
      NotificationPlanner.parseTime((await memory.activeByKey(key))?.fact);

  Future<String> build() async {
    final now = _clock();
    final b = StringBuffer('[ВРЕМЯ] (считает код; опирайся на это, когда говоришь про время)\n');
    b.writeln('Сейчас ${TimeFmt.hm(now)}, ${_wd[now.weekday - 1]}, '
        '${TimeFmt.partOfDay(now)}.');

    final wake = await _mem('schedule.wake_up');
    final bed = await _mem('schedule.bedtime');
    if (wake != null || bed != null) {
      b.writeln('Режим человека: '
          '${wake != null ? 'подъём ${TimeFmt.hmMin(wake)}' : ''}'
          '${wake != null && bed != null ? ', ' : ''}'
          '${bed != null ? 'отбой ${TimeFmt.hmMin(bed)}' : ''}.');
    }

    // Ожидаемые времена основных приёмов.
    final expected = <String, int>{
      'breakfast': await _mem('schedule.breakfast') ??
          (wake != null ? wake + 60 : NotificationPlanner.defaultBreakfast),
      'lunch': await _mem('schedule.lunch') ?? NotificationPlanner.defaultLunch,
      'dinner':
          await _mem('schedule.dinner') ?? NotificationPlanner.defaultDinner,
    };

    final today = await diary.day(now);
    final nowMin = now.hour * 60 + now.minute;

    if (today.isEmpty) {
      b.writeln('Сегодня еды в дневнике нет.');
    } else {
      b.writeln('Что и когда ел сегодня:');
      for (final e in today) {
        final ago = now.difference(e.eatenAt);
        final late = _lateNote(e.meal, e.eatenAt, expected);
        b.writeln('- ${TimeFmt.hm(e.eatenAt)} ${MealKind.ru(e.meal)}'
            '${ago.isNegative ? '' : ' (${TimeFmt.span(ago)} назад)'}'
            '${late.isEmpty ? '' : ', $late'}');
      }
      final last = today.last;
      final gap = now.difference(last.eatenAt);
      b.writeln('С последнего приёма пищи прошло ${TimeFmt.span(gap)}.');
      if (gap >= longGap && TimeFmt.partOfDay(now) != 'ночь') {
        b.writeln('Это долгий перерыв: если человек не ел, строго напомни, '
            'что нельзя голодать и срываться потом.');
      }
    }

    // Просроченные и ещё не наступившие приёмы.
    final logged = {for (final e in today) e.meal};
    final overdue = <String>[];
    final upcoming = <String>[];
    for (final m in const ['breakfast', 'lunch', 'dinner']) {
      if (logged.contains(m)) continue;
      final at = expected[m]!;
      if (nowMin >= at + lateAfter.inMinutes) {
        overdue.add('${MealKind.ru(m)} (ждали в ${TimeFmt.hmMin(at)}, '
            'опоздание ${TimeFmt.span(Duration(minutes: nowMin - at))})');
      } else if (nowMin < at) {
        upcoming.add('${MealKind.ru(m)} в ${TimeFmt.hmMin(at)}');
      } else {
        upcoming.add('${MealKind.ru(m)}: время уже пришло (${TimeFmt.hmMin(at)})');
      }
    }
    if (overdue.isNotEmpty) {
      b.writeln('Не записано, хотя время прошло: ${overdue.join('; ')}. '
          'Спроси, ел ли человек, строго и по делу; не ел, так не пропускай.');
    }
    if (upcoming.isNotEmpty) {
      b.writeln('Впереди: ${upcoming.join('; ')}.');
    }

    // Ночь и поздняя еда.
    final lateEntries =
        today.where((e) => e.eatenAt.hour >= 22 || e.eatenAt.hour < 4).toList();
    if (lateEntries.isNotEmpty) {
      b.writeln('Была еда поздно ночью (после 22:00): отметь, что это '
          'мешает сну и похудению.');
    }
    if (TimeFmt.partOfDay(now) == 'ночь') {
      b.writeln('Сейчас ночь: человеку пора спать. Не предлагай еду, '
          'мягко, но строго отправь отдыхать.');
    }

    // Давно не общались.
    try {
      final msgs = await conversation.lastChatMessages(8);
      final users = msgs.where((m) => m.isUser).toList();
      if (users.length >= 2) {
        final prev = users[users.length - 2].createdAt;
        final gap = now.difference(prev);
        if (gap >= const Duration(hours: 6)) {
          b.writeln('Прошлое сообщение человека было ${TimeFmt.when(prev, now)} '
              '(${TimeFmt.span(gap)} назад).'
              '${gap >= const Duration(days: 1) ? ' Он пропадал: скажи, что ждал, и спроси про еду за это время.' : ''}');
        }
      }
    } catch (_) {}

    // Вес.
    try {
      final w = await profiles.weightHistory(limit: 1);
      if (w.isNotEmpty) {
        final d = TimeFmt.dayOf(now).difference(TimeFmt.dayOf(w.last.at)).inDays;
        b.writeln('Последнее взвешивание: '
            '${d == 0 ? 'сегодня' : d == 1 ? 'вчера' : '$d дн. назад'}.');
      } else {
        b.writeln('Взвешиваний ещё не было.');
      }
    } catch (_) {}

    // Тренировка.
    try {
      final list = await workouts?.recent(limit: 1) ?? const [];
      if (list.isNotEmpty) {
        final d = TimeFmt.dayOf(now).difference(TimeFmt.dayOf(list.first.date)).inDays;
        b.writeln('Последняя тренировка: '
            '${d == 0 ? 'сегодня' : d == 1 ? 'вчера' : '$d дн. назад'}.');
      } else if (workouts != null) {
        b.writeln('Тренировок ещё не записано.');
      }
    } catch (_) {}

    return b.toString().trimRight();
  }

  String _lateNote(String meal, DateTime at, Map<String, int> expected) {
    final exp = expected[meal];
    if (exp == null) return '';
    final min = at.hour * 60 + at.minute;
    final diff = min - exp;
    if (diff >= 90) return 'на ${TimeFmt.span(Duration(minutes: diff))} позже обычного';
    if (diff <= -90) return 'на ${TimeFmt.span(Duration(minutes: -diff))} раньше обычного';
    return '';
  }
}

