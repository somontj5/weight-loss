import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:weightloss/domain/streak/streak_calc.dart';

/// Передаёт данные виджету «Курс» на рабочем столе Android.
/// Дни отправляются номерами (дни с 1970 года), а курс виджет считает сам,
/// чтобы он правильно менялся с наступлением нового дня.
class HomeWidgetBridge {
  static const _channel = MethodChannel('fitty/widget');

  /// Номер дня от 1970-01-01 (как LocalDate.toEpochDay в Kotlin).
  static int epochDay(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;

  static String encodeDays(Iterable<DateTime> days) =>
      (days.map(epochDay).toSet().toList()..sort()).join(',');

  static Future<void> push(Set<DateTime> doneDays, {DateTime? start}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('update', {
        'done': encodeDays(doneDays.map(StreakCalc.dayOf)),
        'start': start == null ? -1 : epochDay(start),
      });
    } on MissingPluginException {
      // тесты и платформы без виджета
    } catch (_) {}
  }
}
