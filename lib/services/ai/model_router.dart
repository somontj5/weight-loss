import 'package:weightloss/config/ai_config.dart';
import 'package:weightloss/domain/context/context_assembler.dart';
import 'package:weightloss/services/ai/ai_exceptions.dart';
import 'package:weightloss/services/ai/gemini_client.dart';
import 'package:weightloss/services/ai/key_store.dart';
import 'package:weightloss/services/ai/media_preparer.dart';
import 'package:weightloss/services/ai/quota_manager.dart';

class RoutedResult {
  const RoutedResult(this.text, this.model, this.switched);
  final String text;
  final String model;

  /// true — основная модель недоступна, ответила запасная.
  final bool switched;
}

/// Выбирает ключ и модель по остатку лимита, переключается на запасные.
/// Ключей может быть много (из [KeyStore] + необязательный ключ из сборки):
/// лимит каждого считается отдельно, поэтому суммарный лимит растёт.
class ModelRouter {
  ModelRouter(this._transport, this._quota, this._config, {KeyStore? keys})
      : _keyStore = keys {
    // Человек поправил список ключей: «плохие» получают второй шанс.
    _keyStore?.addListener(_badKeys.clear);
  }

  final ModelTransport _transport;
  final QuotaManager _quota;
  final AiConfig _config;
  final KeyStore? _keyStore;

  /// Модели, которые Gemini назвал несуществующими: в этом запуске их
  /// больше не опрашиваем.
  final Set<String> _badModels = {};
  Set<String> get badModels => Set.unmodifiable(_badModels);

  /// Ключи, которые сервер отверг (неверный или без доступа).
  final Set<String> _badKeys = {};
  Set<String> get badKeys => Set.unmodifiable(_badKeys);

  int _rr = 0;

  List<ApiKey> allKeys() => [
        ...?_keyStore?.keys,
        if (_config.hasKey &&
            !(_keyStore?.keys.any((k) => k.secret == _config.apiKey.trim()) ??
                false))
          ApiKey(_config.apiKey.trim(), ''),
      ];

  bool get hasKey => allKeys().isNotEmpty;

  Future<RoutedResult> generate(
      {required String system,
      required List<ChatTurn> turns,
      List<Attachment> attachments = const []}) async {
    final keys = allKeys();
    if (keys.isEmpty) throw const AiNoKey();

    // Круговая очередь: нагрузка (и лимит в минуту) делится между ключами.
    final start = _rr++ % keys.length;
    final order = [...keys.skip(start), ...keys.take(start)];

    AiException? last;
    var anyKeyUsable = false;
    for (final k in order) {
      if (_badKeys.contains(k.secret)) continue;
      anyKeyUsable = true;
      final candidates = (await _quota.available(keyId: k.id))
          .where((m) => !_badModels.contains(m.name))
          .toList();
      for (final m in candidates) {
        try {
          final text = await _transport.generate(
              model: m.name,
              system: system,
              turns: turns,
              attachments: attachments,
              apiKey: k.secret);
          await _quota.recordSuccess(m.name, keyId: k.id);
          return RoutedResult(
              text, m.name, m.name != _config.models.first.name);
        } on AiRateLimited catch (e) {
          if (e.daily) await _quota.markExhausted(m, keyId: k.id);
          last = e;
        } on AiUnavailable catch (e) {
          last = e;
        } on AiModelNotFound catch (e) {
          _badModels.addAll(e.models);
          last = e;
        } on AiBadKey catch (e) {
          _badKeys.add(k.secret);
          last = e;
          break; // этим ключом дальше не пробуем, берём следующий
        } on AiOffline {
          rethrow; // с другим ключом сети не станет больше
        }
        // AiBlocked пробрасывается сам.
      }
    }

    if (!anyKeyUsable) throw const AiBadKey();
    if (last is AiBadKey) throw const AiBadKey();
    if (last is AiModelNotFound) throw AiModelNotFound(_badModels.toList());
    if (last == null) {
      // Ни один запрос не ушёл: лимит кончился у всех ключей.
      if (_badModels.isNotEmpty) throw AiModelNotFound(_badModels.toList());
      throw const AiLimitReached();
    }
    // Если лимит кончился у всех ключей — говорим об этом честно.
    if (last is AiRateLimited && last.daily) {
      var left = false;
      for (final k in keys) {
        if (_badKeys.contains(k.secret)) continue;
        if ((await _quota.available(keyId: k.id)).isNotEmpty) left = true;
      }
      if (!left) throw const AiLimitReached();
    }
    throw last;
  }
}
