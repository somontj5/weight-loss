/// Ошибки ИИ с честными сообщениями для человека.
sealed class AiException implements Exception {
  const AiException(this.userMessage);
  final String userMessage;

  @override
  String toString() => '$runtimeType: $userMessage';
}

/// Нет интернета.
class AiOffline extends AiException {
  const AiOffline()
      : super('Нет связи с интернетом, поэтому я не могу ответить. '
            'Сообщение сохранено, напиши мне ещё раз, когда сеть появится.');
}

/// Ключ не задан.
class AiNoKey extends AiException {
  const AiNoKey()
      : super('Ключ Gemini не добавлен, я работаю в демо-режиме '
            'и отвечаю заготовками. Добавь ключ в настройках.');
}

/// Ключ неверный или не имеет доступа.
class AiBadKey extends AiException {
  const AiBadKey()
      : super('Ключ Gemini не подошёл (неверный или без доступа). '
            'Проверь или замени ключи в настройках.');
}

/// Дневной лимит исчерпан у всех моделей.
class AiLimitReached extends AiException {
  const AiLimitReached()
      : super('На сегодня бесплатный лимит моих ответов закончился '
            '(у всех ключей). Он обновится завтра. Можно добавить ещё ключи '
            'в настройках: тогда лимит будет больше.');
}

/// Слишком частые запросы (лимит в минуту).
class AiRateLimited extends AiException {
  const AiRateLimited({this.daily = false})
      : super('Сейчас слишком много запросов подряд. '
            'Подожди минуту и напиши ещё раз.');
  final bool daily;
}

/// Сбой на стороне сервиса или неожиданный ответ.
class AiUnavailable extends AiException {
  const AiUnavailable([String? detail])
      : super('Сервис ответов сейчас не отвечает. Попробуй через минуту.');
}

/// Ответ заблокирован фильтрами безопасности.
class AiBlocked extends AiException {
  const AiBlocked()
      : super('Я не смог ответить на это сообщение. '
            'Попробуй переформулировать.');
}

/// Модель не найдена (404, либо 400 с текстом «model not found»).
class AiModelNotFound extends AiException {
  AiModelNotFound(List<String> models)
      : models = List.unmodifiable(models),
        super('Gemini не нашёл модель «${models.join('», «')}». '
            'Скорее всего, модель закрыта для вашего ключа или '
            'переименована. Попробуй добавить другой ключ или обнови приложение.');
  final List<String> models;
}
