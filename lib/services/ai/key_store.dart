import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Ключ Gemini + короткий стабильный id (для счётчика лимита по ключу).
class ApiKey {
  const ApiKey(this.secret, this.id);
  final String secret;

  /// Пустой id — «ключ из сборки» (совместимость со старым счётчиком).
  final String id;

  String get masked => secret.length <= 10
      ? '••••'
      : '${secret.substring(0, 4)}…${secret.substring(secret.length - 4)}';
}

/// Список ключей Gemini, которые человек вводит в приложении.
/// Несколько ключей = суммарный лимит больше: когда у одного кончился
/// лимит, приложение берёт следующий.
class KeyStore extends ChangeNotifier {
  KeyStore({SharedPreferences? prefs}) : _prefs = prefs;

  static const _prefKey = 'gemini_api_keys';
  SharedPreferences? _prefs;
  final List<String> _keys = [];

  List<ApiKey> get keys => [for (final k in _keys) ApiKey(k, idOf(k))];
  bool get hasKeys => _keys.isNotEmpty;

  /// Стабильный короткий id ключа (не раскрывает сам ключ).
  static String idOf(String secret) {
    var h = 5381;
    for (final c in secret.codeUnits) {
      h = ((h * 33) ^ c) & 0x7fffffff;
    }
    return h.toRadixString(36);
  }

  /// Достаёт ключи из свободного текста: через пробел, запятую, перенос.
  static final _edge = RegExp(r'''^["'`(\[<]+|["'`)\]>.]+$''');

  static List<String> parse(String text) {
    final out = <String>[];
    for (final p in text.split(RegExp(r'[\s,;]+'))) {
      // убираем кавычки/скобки по краям и точку в конце фразы
      var k = p.trim().replaceAll(_edge, '');
      // Новые ключи Google начинаются с «AQ.» и содержат точку.
      if (k.length >= 16 &&
          RegExp(r'^[A-Za-z0-9_\-.~]+$').hasMatch(k) &&
          !out.contains(k)) {
        out.add(k);
      }
    }
    return out;
  }

  /// Классический ключ Google AI Studio.
  static bool isClassic(String k) => k.startsWith('AIza');

  Future<void> load() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      final raw = _prefs!.getString(_prefKey);
      _keys.clear();
      if (raw != null) {
        final l = jsonDecode(raw);
        if (l is List) _keys.addAll(l.whereType<String>());
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      _prefs ??= await SharedPreferences.getInstance();
      await _prefs!.setString(_prefKey, jsonEncode(_keys));
    } catch (_) {}
  }

  /// Добавляет новые ключи, возвращает сколько реально добавлено.
  Future<int> add(Iterable<String> secrets) async {
    var n = 0;
    for (final s in secrets) {
      if (!_keys.contains(s)) {
        _keys.add(s);
        n++;
      }
    }
    if (n > 0) {
      await _save();
      notifyListeners();
    }
    return n;
  }

  Future<void> remove(String secret) async {
    if (_keys.remove(secret)) {
      await _save();
      notifyListeners();
    }
  }

  Future<void> clear() async {
    _keys.clear();
    await _save();
    notifyListeners();
  }

  /// Бесплатная проверка ключа (запрос списка моделей, лимит не тратит).
  /// true — подошёл, false — не подошёл, null — не удалось проверить (сеть).
  static Future<bool?> validate(String secret, {http.Client? client}) async {
    final c = client ?? http.Client();
    try {
      final r = await c
          .get(
            Uri.parse(
                'https://generativelanguage.googleapis.com/v1beta/models?pageSize=1'),
            headers: {'x-goog-api-key': secret},
          )
          .timeout(const Duration(seconds: 12));
      if (r.statusCode == 200) return true;
      if (r.statusCode == 400 || r.statusCode == 401 || r.statusCode == 403) {
        return false;
      }
      return null;
    } catch (_) {
      return null;
    } finally {
      if (client == null) c.close();
    }
  }
}
