import 'package:flutter/foundation.dart';

import 'package:weightloss/domain/diary/diary_service.dart';
import 'package:weightloss/domain/streak/streak_calc.dart';
import 'package:weightloss/services/home_widget_bridge.dart';

/// Достаёт дни с записями еды из дневника и считает «курс».
class StreakService {
  StreakService(this._diary, {this.startedAt, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DiaryService _diary;

  /// Дата начала пути (регистрация или первое взвешивание), если известна.
  final Future<DateTime?> Function()? startedAt;
  final DateTime Function() _clock;

  /// Меняется при каждой новой записи еды: на него подписан виджет.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  void touch() => revision.value++;

  Future<StreakState> state() async {
    final now = _clock();
    final today = StreakCalc.dayOf(now);
    // Глубина: достаточно, чтобы посчитать длинную серию и лучший результат.
    final from = today.subtract(const Duration(days: 400));
    final entries =
        await _diary.repo.between(from, today.add(const Duration(days: 1)));
    final days = {for (final e in entries) StreakCalc.dayOf(e.eatenAt)};
    DateTime? s;
    try {
      s = await startedAt?.call();
    } catch (_) {}
    // Виджет на рабочем столе обновляется при каждом пересчёте.
    HomeWidgetBridge.push(days, start: s);
    return StreakCalc.compute(days, now, startedAt: s);
  }

  static const _wd = [
    'понедельник', 'вторник', 'среду', 'четверг', 'пятницу', 'субботу',
    'воскресенье'
  ];
  static const _wdNom = [
    'понедельник', 'вторник', 'среда', 'четверг', 'пятница', 'суббота',
    'воскресенье'
  ];

  /// «в среду, 12.03» для фразы Fitty.
  static String dayPhrase(DateTime d) =>
      '${d.weekday == 2 ? 'во' : 'в'} ${_wd[d.weekday - 1]}, '
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';

  static String dayName(DateTime d) => _wdNom[d.weekday - 1];

  static String iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Блок [КУРС] для модели: только факты.
  Future<String> block() async {
    final s = await state();
    final b = StringBuffer('[КУРС] (дни, когда человек вёл рацион; факты от кода)\n');
    b.writeln('Текущий курс: ${s.current} ${StreakCalc.daysWord(s.current)}. '
        'Лучший: ${s.best}. Сегодня записи '
        '${s.todayDone ? 'есть' : 'пока нет'}.');
    if (s.atRisk) {
      b.writeln('Если сегодня ничего не записать, курс прервётся: напомни об '
          'этом строго, но без злости.');
    }
    if (s.hasMissed) {
      b.writeln('Пропущенные дни (записей нет, их можно восполнить: если '
          'человек расскажет, что ел, и ты отправишь log_food с полем date, '
          'день засчитается в курс): '
          '${s.missedDays.take(5).map((d) => '${iso(d)} (${dayName(d)})').join(', ')}.');
    } else {
      b.writeln('Пропущенных дней нет.');
    }
    b.writeln('Слова «дней подряд» не употребляй: говори «курс», «держишь '
        'курс», «не сбиваешься».');
    return b.toString().trimRight();
  }
}
