import 'package:weightloss/config/ai_config.dart';
import 'package:weightloss/config/context_config.dart';
import 'package:weightloss/data/db/app_database.dart';
import 'package:weightloss/data/db/connection.dart';
import 'package:weightloss/data/repositories/conversation_repository_impl.dart';
import 'package:weightloss/data/repositories/data_export_service.dart';
import 'package:weightloss/data/repositories/memory_repository_impl.dart';
import 'package:weightloss/data/repositories/profile_repository_impl.dart';
import 'package:weightloss/data/repositories/usage_repository.dart';
import 'package:weightloss/domain/context/context_assembler.dart';
import 'package:weightloss/data/repositories/diary_repository_impl.dart';
import 'package:weightloss/data/repositories/settings_repository_impl.dart';
import 'package:weightloss/services/ai/fitty_persona.dart';
import 'package:weightloss/domain/actions/action_dispatcher.dart';
import 'package:weightloss/domain/actions/set_activity_handler.dart';
import 'package:weightloss/domain/context/part2_stubs.dart';
import 'package:weightloss/data/repositories/notification_schedule_repository_impl.dart';
import 'package:weightloss/domain/actions/notification_handlers.dart';
import 'package:weightloss/domain/notifications/notification_gateway.dart';
import 'package:weightloss/domain/notifications/notification_models.dart'
    show PlanInput;
import 'package:weightloss/domain/notifications/notification_service.dart';
import 'package:weightloss/data/media_store.dart';
import 'package:weightloss/domain/workouts/custom_exercises.dart';
import 'package:weightloss/domain/workouts/exercise_catalog.dart';
import 'package:weightloss/domain/workouts/workout_log.dart';
import 'package:weightloss/domain/workouts/workout_plan.dart';
import 'package:weightloss/domain/history/history_block.dart';
import 'package:weightloss/domain/streak/streak_service.dart';
import 'package:weightloss/domain/time/time_block.dart';
import 'package:weightloss/services/ai/key_store.dart';
import 'package:weightloss/services/local_notification_gateway.dart';
import 'package:weightloss/domain/diary/diary_calc.dart';
import 'package:weightloss/domain/diary/diary_service.dart';
import 'package:weightloss/domain/settings/settings_repository.dart';
import 'package:weightloss/domain/memory/memory_service.dart';
import 'package:weightloss/domain/profile_service.dart';
import 'package:weightloss/domain/repositories/repositories.dart';
import 'package:weightloss/data/repositories/meal_plan_repository_impl.dart';
import 'package:weightloss/domain/actions/plan_meals_handler.dart';
import 'package:weightloss/domain/actions/update_weight_handler.dart';
import 'package:weightloss/domain/ration/meal_plan_repository.dart';
import 'package:weightloss/domain/ration/ration_models.dart';
import 'package:weightloss/domain/ration/ration_service.dart';
import 'package:weightloss/domain/weight/weight_service.dart';
import 'package:weightloss/services/ai/gemini_client.dart';
import 'package:weightloss/services/ai/model_router.dart';
import 'package:weightloss/services/ai/quota_manager.dart';
import 'package:weightloss/services/chat_service.dart';

/// Сборка всех зависимостей в одном месте (простая ручная DI).
class AppDeps {
  AppDeps._(
    this.db,
    this.aiConfig,
    this.contextConfig, [
    NotificationGateway? gateway,
    KeyStore? keyStore,
  ]) {
    profiles = ProfileRepositoryImpl(db);
    memoryRepo = MemoryRepositoryImpl(db);
    conversation = ConversationRepositoryImpl(db);
    final usage = UsageRepository(db);
    keys = keyStore ?? KeyStore();
    quota = QuotaManager(usage, aiConfig);
    memoryService = MemoryService(memoryRepo);
    media = MediaStore();
    exporter = DataExportService(db, media);

    settings = SettingsRepositoryImpl(db);
    profileService = ProfileService(profiles, settings: settings);
    diary = DiaryService(DiaryRepositoryImpl(db));
    diarySource = DbDiarySource(diary);
    diaryCalc = DiaryCalc(
      diary: diary,
      source: diarySource,
      profiles: profiles,
      settings: settings,
    );
    final schedule = NotificationScheduleRepositoryImpl(db);
    notifications = NotificationService(
      gateway: gateway ?? LocalNotificationGateway(),
      settings: settings,
      schedule: schedule,
      memory: memoryRepo,
      profiles: profiles,
      diary: diary,
    );
    customExercises = CustomExerciseService(db, media);
    workoutLog = WorkoutLog(db, profiles);
    workoutPlan = WorkoutPlanService(
      db: db,
      catalogReady: customExercises.ensureLoaded,
      settings: settings,
      healthText: () async {
        final facts = await memoryRepo.active();
        return facts
            .where(
              (f) =>
                  f.category == 'health' ||
                  f.key.startsWith('health.') ||
                  f.key.startsWith('feeling.'),
            )
            .map((f) => f.fact)
            .join('; ');
      },
      trainingMinutes: () async =>
          (await profiles.getProfile())?.trainingMinutes ?? 20,
    );
    history = HistoryBlock(db, workoutLog);
    streak = StreakService(
      diary,
      startedAt: () async => (await profiles.getGoal())?.startDate,
    );
    timeBlock = TimeBlock(
      diary: diary,
      memory: memoryRepo,
      profiles: profiles,
      conversation: conversation,
      workouts: workoutLog,
    );
    mealPlanRepo = MealPlanRepositoryImpl(db);
    ration = RationService(
      repo: mealPlanRepo,
      profiles: profiles,
      memory: memoryRepo,
      diary: diary,
      settings: settings,
      onChanged: notifications.reschedule,
      ask: (system, user) async {
        final r = await router.generate(
          system: system,
          turns: [ChatTurn('user', user)],
        );
        return r.text;
      },
    );
    weight = WeightService(
      profiles: profiles,
      profileService: profileService,
      settings: settings,
      onNormChanged: () async {
        final t = RationService.dayOf(DateTime.now());
        await ration.generate(
          days: [
            for (var i = 0; i < RationService.horizonDays; i++)
              t.add(Duration(days: i)),
          ],
          reason:
              'норма калорий изменилась после нового взвешивания: поправь будущие дни',
        );
      },
    );
    notifications.rationInfo = () async {
      final now = DateTime.now();
      final today = RationService.dayOf(now);
      final items = await mealPlanRepo.between(
        today,
        today.add(const Duration(days: 8)),
      );
      final times = <String, Map<String, int>>{};
      final days = <String>{};
      for (final i in items) {
        final k = PlanInput.dayKey(i.date);
        days.add(k);
        if (i.meal == MealSlot.breakfast ||
            i.meal == MealSlot.lunch ||
            i.meal == MealSlot.dinner) {
          times.putIfAbsent(k, () => {})[i.meal] = i.minuteOfDay;
        }
      }
      return (times: times, days: days);
    };
    notifications.lastWeighAt = () async {
      final w = await profiles.weightHistory(limit: 1);
      return w.isEmpty ? null : w.last.at;
    };
    dispatcher = ActionDispatcher(
      memory: memoryService,
      diary: diary,
      calc: diaryCalc,
      ration: ration,
      handlers: [
        PlanMealsHandler(ration),
        UpdateWeightHandler(weight),
        SetActivityHandler(profileService),
        ScheduleNotificationHandler(notifications, schedule),
        LogWorkoutHandler(workoutLog),
        PlanWorkoutHandler(workoutPlan),
      ],
    );

    assembler = ContextAssembler(
      profiles: profiles,
      memory: memoryRepo,
      conversation: conversation,
      diary: diarySource,
      workouts: DbWorkoutHistorySource(workoutLog),
      rationBlock: ration.block,
      weightBlock: weight.block,
      config: contextConfig,
    );
    router = ModelRouter(GeminiClient(aiConfig), quota, aiConfig, keys: keys);
    chat = ChatService(
      assembler: assembler,
      router: router,
      dispatcher: dispatcher,
      calc: diaryCalc,
      onScheduleDirty: notifications.reschedule,
      userPrompt: () => settings.get(FittyPersona.userPromptKey),
      coachBlock: workoutLog.block,
      workoutBlock: () async {
        await customExercises.ensureLoaded();
        return '${ExerciseCatalog.aiBlock()}\n\n${await workoutPlan.block()}';
      },
      timeBlock: timeBlock.build,
      streakBlock: streak.block,
      historyBlock: history.build,
      afterReply: () async {
        await weight.commitAsked();
        streak.touch();
      },
      conversation: conversation,
      aiConfig: aiConfig,
      contextConfig: contextConfig,
    );
  }

  factory AppDeps.create({
    AiConfig aiConfig = AiConfig.defaults,
    ContextConfig contextConfig = ContextConfig.defaults,
    NotificationGateway? gateway,
    KeyStore? keyStore,
  }) => AppDeps._(
    AppDatabase(openDeviceDatabase()),
    aiConfig,
    contextConfig,
    gateway,
    keyStore,
  );

  /// Для тестов: своя база (например, в памяти).
  factory AppDeps.withDatabase(
    AppDatabase db, {
    NotificationGateway? gateway,
    KeyStore? keyStore,
  }) => AppDeps._(
    db,
    AiConfig.defaults,
    ContextConfig.defaults,
    gateway,
    keyStore,
  );

  final AppDatabase db;
  final AiConfig aiConfig;
  final ContextConfig contextConfig;

  late final ProfileRepository profiles;
  late final MemoryRepository memoryRepo;
  late final ConversationRepository conversation;
  late final QuotaManager quota;
  late final ProfileService profileService;
  late final MemoryService memoryService;
  late final MediaStore media;
  late final CustomExerciseService customExercises;
  late final DataExportService exporter;
  late final SettingsRepository settings;
  late final DiaryService diary;
  late final DbDiarySource diarySource;
  late final DiaryCalc diaryCalc;
  late final NotificationService notifications;
  late final KeyStore keys;
  late final WorkoutLog workoutLog;
  late final WorkoutPlanService workoutPlan;
  late final HistoryBlock history;
  late final StreakService streak;
  late final TimeBlock timeBlock;
  late final MealPlanRepository mealPlanRepo;
  late final RationService ration;
  late final WeightService weight;
  late final ActionDispatcher dispatcher;
  late final ContextAssembler assembler;
  late final ModelRouter router;
  late final ChatService chat;
}
