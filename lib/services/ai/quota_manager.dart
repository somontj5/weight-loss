import 'package:weightloss/config/ai_config.dart';
import 'package:weightloss/data/repositories/usage_repository.dart';

/// Дневной счётчик запросов по каждой модели и выбор модели.
/// Google сбрасывает бесплатные лимиты в полночь по тихоокеанскому времени,
/// поэтому «день» считаем по нему.
class QuotaManager {
  QuotaManager(this._usage, this._config, {DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final UsageRepository _usage;
  final AiConfig _config;
  final DateTime Function() _clock;

  /// Ключ дня по тихоокеанскому времени (учтён переход на летнее время США).
  static String pacificDay(DateTime now) {
    final utc = now.toUtc();
    final pt = utc.add(Duration(hours: _isUsDst(utc) ? -7 : -8));
    String two(int v) => v.toString().padLeft(2, '0');
    return '${pt.year}-${two(pt.month)}-${two(pt.day)}';
  }

  // DST в США: со 2-го воскресенья марта (10:00 UTC) до 1-го воскресенья
  // ноября (09:00 UTC).
  static bool _isUsDst(DateTime utc) {
    DateTime nthSunday(int month, int n, int hourUtc) {
      var d = DateTime.utc(utc.year, month, 1, hourUtc);
      while (d.weekday != DateTime.sunday) {
        d = d.add(const Duration(days: 1));
      }
      return d.add(Duration(days: 7 * (n - 1)));
    }

    final start = nthSunday(3, 2, 10);
    final end = nthSunday(11, 1, 9);
    return !utc.isBefore(start) && utc.isBefore(end);
  }

  String get today => pacificDay(_clock());

  int _effectiveLimit(ModelQuota m) =>
      (m.dailyLimit - _config.safetyMargin).clamp(1, m.dailyLimit);

  /// Имя счётчика: у каждого ключа свой лимит. Пустой keyId — ключ из
  /// сборки (старый формат счётчика).
  static String slot(String model, String keyId) =>
      keyId.isEmpty ? model : '$model|$keyId';

  Future<int> used(String model, {String keyId = ''}) =>
      _usage.count(today, slot(model, keyId));

  Future<int> remaining(ModelQuota m, {String keyId = ''}) async =>
      (_effectiveLimit(m) - await used(m.name, keyId: keyId))
          .clamp(0, m.dailyLimit);

  /// Модели, у которых ещё есть лимит (у данного ключа), по приоритету.
  Future<List<ModelQuota>> available({String keyId = ''}) async {
    final out = <ModelQuota>[];
    for (final m in _config.models) {
      if (await remaining(m, keyId: keyId) > 0) out.add(m);
    }
    return out;
  }

  Future<void> recordSuccess(String model, {String keyId = ''}) =>
      _usage.increment(today, slot(model, keyId));

  /// Сервер сказал, что дневной лимит кончился.
  Future<void> markExhausted(ModelQuota m, {String keyId = ''}) =>
      _usage.setAtLeast(today, slot(m.name, keyId), _effectiveLimit(m));

  /// Сколько ответов осталось по каждой модели, сумма по всем ключам.
  Future<Map<String, int>> remainingByModel(
      {List<String> keyIds = const ['']}) async {
    final out = <String, int>{};
    for (final m in _config.models) {
      var sum = 0;
      for (final id in keyIds) {
        sum += await remaining(m, keyId: id);
      }
      out[m.name] = sum;
    }
    return out;
  }
}
