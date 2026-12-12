/// Чистка текста от эмодзи и значков-картинок. Приложение их не показывает:
/// ни в интерфейсе, ни в ответах ИИ, ни в уведомлениях.
class PlainText {
  static final RegExp _emoji = RegExp(
    '[\u{1F000}-\u{1FAFF}'
    '\u{2600}-\u{27BF}'
    '\u{2B00}-\u{2BFF}'
    '\u{2300}-\u{23FF}'
    '\u{2190}-\u{21FF}'
    '\u{FE00}-\u{FE0F}'
    '\u{200D}\u{20E3}\u{E0020}-\u{E007F}]',
    unicode: true,
  );

  /// Убирает эмодзи, схлопывает лишние пробелы, сохраняя переносы строк.
  static String strip(String s) {
    if (s.isEmpty) return s;
    var t = s.replaceAll(_emoji, '');
    t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
    t = t.replaceAll(RegExp(r'[ \t]+\n'), '\n');
    t = t.replaceAll(RegExp(r' +([.,!?;:])'), r'$1');
    return t.trim();
  }
}
