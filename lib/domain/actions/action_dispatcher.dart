import 'package:weightloss/domain/diary/diary_calc.dart';
import 'package:weightloss/domain/diary/diary_service.dart';
import 'package:weightloss/domain/diary/food_action.dart';
import 'package:weightloss/domain/memory/memory_service.dart';
import 'package:weightloss/domain/ration/ration_service.dart';
import 'package:weightloss/services/ai/reply_parser.dart';

/// Откуда пришло сообщение человека.
class DispatchContext {
  const DispatchContext({
    required this.userMessageId,
    required this.now,
    this.images = const [],
    this.hasAudio = false,
  });

  final int userMessageId;
  final DateTime now;
  final List<String> images;
  final bool hasAudio;

  String get foodSource => images.isNotEmpty
      ? 'chat_photo'
      : (hasAudio ? 'chat_voice' : 'chat_text');
}

class DispatchResult {
  const DispatchResult({
    this.memoryChanged = false,
    this.footers = const [],
    this.food,
    this.ignored = const [],
    this.clarify = false,
  });

  final bool memoryChanged;

  /// Строки, которые код добавляет под ответ Fitty.
  final List<String> footers;
  final FoodLogOutcome? food;

  /// Принятые, но пока не исполняемые действия (тренер, уведомления…).
  final List<String> ignored;
  final bool clarify;

  static const empty = DispatchResult();
}

/// ЕДИНАЯ точка обработки действий из ответа модели. Любое действие,
/// которого здесь нет, принимается и тихо игнорируется.
class ActionDispatcher {
  ActionDispatcher({
    required this.memory,
    this.diary,
    this.calc,
    this.ration,
    this.handlers = const [],
  });

  final MemoryService memory;
  final DiaryService? diary;
  final DiaryCalc? calc;

  /// Рацион: статус пункта обновляется по ссылке plan_item_id из log_food.
  final RationService? ration;

  /// Дополнительные обработчики (например, set_activity).
  final List<ActionHandler> handlers;

  /// Сколько записей о пропущенных днях принимаем за один ответ.
  static const maxBackfillPerReply = 8;

  /// Типы действий частей 2Б/3: пока принимаются и игнорируются.
  static const deferredTypes = {
    'schedule_notification',
    'cancel_notification',
    'coach_plan',
    'coach_note',
  };

  Future<DispatchResult> handle(ParsedReply parsed, DispatchContext ctx) async {
    var memoryChanged = false;
    final footers = <String>[];
    final ignored = <String>[];
    FoodLogOutcome? food;

    // 1. Память.
    final updates = parsed.memoryUpdates;
    if (updates.isNotEmpty) {
      try {
        final r = await memory.apply(
          updates,
          sourceMessageId: ctx.userMessageId,
        );
        memoryChanged = r.added + r.replaced + r.forgotten > 0;
      } catch (_) {
        // память не должна ронять ответ
      }
    }

    // 2. Уточнение: еду не записываем, считаем вопрос.
    if (calc != null) {
      try {
        final streak = await calc!.clarifyStreak();
        if (parsed.clarify) {
          if (streak < DiaryCalc.maxClarify) {
            await calc!.setClarifyStreak(streak + 1);
          }
        } else if (streak != 0) {
          await calc!.setClarifyStreak(0);
        }
      } catch (_) {}
    }

    // 3. Остальные действия по порядку. log_food — не больше одного
    // на сообщение.
    var foodDone = false;
    var backfillCount = 0;
    final backfillDays = <DateTime>{};
    for (final a in parsed.actions) {
      switch (a.type) {
        case 'save_memory':
          break; // уже обработано выше
        case 'log_food':
          if (diary == null || parsed.clarify) {
            ignored.add(a.type);
            break;
          }
          final req = FoodActionParser.parse(a.data, ctx.now);
          if (req == null) {
            ignored.add('log_food(некорректно)');
            break;
          }
          // О сегодняшней еде: не больше одной записи за ответ. О пропущенном
          // дне человек может рассказать про завтрак, обед и ужин сразу.
          if (req.backfill) {
            if (backfillCount >= maxBackfillPerReply) {
              ignored.add('log_food(много)');
              break;
            }
            backfillCount++;
            backfillDays.add(req.day!);
          } else {
            if (foodDone) {
              ignored.add(a.type);
              break;
            }
            foodDone = true;
          }
          try {
            food = await diary!.apply(
              req,
              messageId: ctx.userMessageId,
              source: ctx.foodSource,
              photos: ctx.foodSource == 'chat_photo' ? ctx.images : const [],
            );
            try {
              final e = food.entry;
              if (ration != null && e != null) {
                if (food.kind == FoodOutcomeKind.deleted) {
                  if (e.planItemId != null) await ration!.unlinkFood(e.planItemId!);
                } else if (e.planItemId != null) {
                  await ration!.linkFood(
                    e.planItemId!,
                    status: a.data['plan_status']?.toString(),
                  );
                }
              }
            } catch (_) {}
            // Подвал по каждой записи только для сегодняшней еды; о прошлых
            // днях одна общая строка ниже.
            if (!req.backfill) {
              final f = await calc?.footer(food);
              if (f != null) footers.add(f);
            }
          } catch (_) {
            ignored.add('log_food(ошибка)');
          }
        default:
          var taken = false;
          for (final h in handlers) {
            if (h.type != a.type) continue;
            try {
              final line = await h.handle(a.data, ctx);
              if (line != null) footers.add(line);
              taken = true;
            } catch (_) {
              taken = true;
            }
            break;
          }
          if (!taken) ignored.add(a.type);
      }
    }

    if (backfillCount > 0 && calc != null) {
      try {
        final f = await calc!.backfillFooter(backfillDays, ctx.now);
        if (f != null) footers.add(f);
      } catch (_) {}
    }

    return DispatchResult(
      memoryChanged: memoryChanged,
      footers: footers,
      food: food,
      ignored: ignored,
      clarify: parsed.clarify,
    );
  }
}

/// Обработчик одного типа действия. Возвращает строку-подвал или null.
abstract class ActionHandler {
  String get type;
  Future<String?> handle(Map<String, dynamic> data, DispatchContext ctx);
}
