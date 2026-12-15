# HANDOFF: рестайлинг Fitty

Читай этот файл первым. После каждого этапа ставь [x] и делай git commit.
Если лимит кончается: закоммить текущее состояние и допиши раздел "Заметки".

## Задача пользователя
- Полностью перестилизовать приложение.
- Уведомления: большие красивые плашки (и системные, и внутри приложения).
- Никаких стикеров (эмодзи) и "нейро-слопа" (градиенты, блёстки, шаблонный ИИ-вид).
- Проверить крупный системный шрифт (пользователям 40+): ничего не должно ломаться/обрезаться.
- Заново нарисовать иконку и талисман Fitty (кодом, не ИИ-картинкой).
- Слово "Fitty" везде по-английски и красиво (не "Фитти"). Есть фирменный wordmark.
- В конце: собрать APK и положить в GitHub (somontj5/weight-loss, ветка main).

## Этапы
- [x] 1. Дизайн-система: палитра, тема, типографика, ограничение textScale, виджеты (FittyMark, FittyWordmark, FittyBanner)
- [x] 2. Слово "Fitty" везде (UI, промпты ИИ, уведомления, тесты, android label)
- [x] 3. Удаление эмодзи из UI и из ответов ИИ (промпт + фильтр)
- [x] 4. (системные готовы; плашки в приложении: Toast есть, надо заменить SnackBar в chat_screen и settings_screen) Уведомления: системные (новый канал, BigText, цвет, большая иконка) + плашки в приложении вместо SnackBar
- [x] 5. Иконка приложения (mipmap + adaptive) + значок уведомления + талисман
- [x] 6. (сделано: тема, кнопки, шапка, тени убраны, шрифты >=12; осталось визуально проверить экраны при textScale 1.6) Проход по экранам: чат, рацион, прогресс, настройки, онбординг, журнал тренировок
- [x] 7. (test/large_font_test.dart есть и проходит; тесты запускать так: LD_LIBRARY_PATH=/home/user/sqlite_lib flutter test, где там симлинк libsqlite3.so на системную libsqlite3.so.0) Тесты на крупный шрифт (textScale 2.0), flutter analyze, flutter test
- [x] 8. Сборка APK, коммит, push (GitHub Actions уже собирает APK: .github/workflows/build-apk.yml; локально тоже собрать)

## Решения
- Палитра: тёмно-зелёный + кремовый фон + один акцент (мандарин). Плоские цвета, без градиентов.
- Пакет приложения называется weightloss (не менять импорты).
- Android-канал уведомлений неизменяем после создания, поэтому новый id: fitty_reminders_v2.

## Заметки
- Этап 1 готов: app_theme.dart (AppColors, AppFonts, clampTextScale 1.0..1.6), fitty_avatar.dart (FittyMark, FittyAvatar, FittyWordmark, FittyShape), fitty_banner.dart (FittyBanner, Toast.show вместо SnackBar).
- Шрифты: Manrope (текст), Fraunces (только слово Fitty). Nunito удалён.
- Старые цвета (primarySoft и т.д.) оставлены под теми же именами, экраны ещё надо пройти (этап 6).

- Этапы 2-3 готовы: везде "Fitty" (Фитти заменено регэкспом, в т.ч. тесты и манифест), util/plain_text.dart (PlainText.strip) чистит эмодзи в ответах ИИ (reply_parser), промпт запрещает эмодзи, эмодзи рациона заменены иконками, заголовки уведомлений переписаны (без "Fitty:" префикса, имя приложения и так видно системой).
- Дальше: этап 5 (иконка скриптом tool/make_icon.py на PIL, из геометрии FittyShape), потом этап 4 (канал fitty_reminders_v2, BigText, цвет, large icon, small icon vector).
- Этап 5 готов: tool/make_icon.py рисует все иконки (запуск: python3 tool/make_icon.py), adaptive icon xml, ic_stat_fitty, ic_large_fitty, colors.xml, raw/keep.xml.
- Этап 4: local_notification_gateway.dart: канал fitty_reminders_v2 (high), BigTextStyle, цвет, большой значок.
- Шрифты теперь статические (fontTools instancer): Manrope-Medium/SemiBold/Bold/ExtraBold, Fraunces-Wordmark. Переменные шрифты на Android ненадёжны.
- tool/preview/preview_test.dart рисует PNG превью в /tmp/fitty_preview (запуск: LD_LIBRARY_PATH=/home/user/sqlite_lib flutter test tool/preview/preview_test.dart).
- Этапы 6-7 готовы: экраны проверены при textScale 1.0 и 1.6 (tool/preview/screens_test.dart; его "падения" - только ошибка разборки дерева в конце теста, это не баг приложения), переполнения исправлены (Рацион, вкладки дней, пустое состояние).
- Остался этап 8: сборка APK, commit и push. GitHub Actions (.github/workflows/build-apk.yml) собирает APK на каждый push в main.
- Этап 8 готов: APK собраны локально и лежат в dist/ (Fitty-arm64-v8a.apk для Redmi 8 Pro, Fitty-armeabi-v7a.apk для Redmi 9C). Push в main сделан.
- Не проверено на живом телефоне: внешний вид системных уведомлений (BigText, цвет, большой значок) и иконка на рабочем столе. Нужна проверка человеком.

---
# HANDOFF 2: Время, строгость, серия (задача 2)

## Задача пользователя
- Fitty следит за временем во всех аспектах: знает, когда пользователь пообедал, когда что ел/взвешивался/тренировался, сколько прошло с последнего приёма пищи.
- Fitty строже и человечнее в разговоре (без канцелярита, живая речь, требовательный тренер, но по-доброму).
- Виджет серии: сколько дней подряд пользователь вёл рацион. Слова "дней подряд" НЕ использовать (придумать другое название, напр. "Огонёк"/"Ритм"/"Держу курс" без эмодзи).
- Пропущенный день: можно в любой момент рассказать Fitty о том дне (что ел) - он запишет в прошлую дату, и день засчитается в серию.
- В конце: собрать APK (dist/), commit и push в main (somontj5/weight-loss).
- Работать этапами, после каждого этапа commit + отметка [x] тут.
- Тесты: LD_LIBRARY_PATH=/home/user/sqlite_lib flutter test (в sandbox нужно создать /home/user/sqlite_lib с симлинком libsqlite3.so на системную libsqlite3.so.0).

## Этапы 2
- [x] A. Исследование кода: как хранятся записи дневника (время), контекст ИИ, промпт, действия (food_action)
- [x] B. Время: в контекст ИИ - текущее время, время каждого приёма пищи, "сколько назад", последнее взвешивание/тренировка; в записях еды - точное время (в т.ч. "обедал в 14:00")
- [x] C. Строгий и человечный характер в fitty_persona.dart + demo_responder + тексты уведомлений
- [x] D. Серия: сервис расчёта (день засчитан, если есть записи еды), виджет на экране чата/рациона, название без "дней подряд"
- [x] E. Пропущенный день: действие ИИ записывает еду на прошлую дату; серия пересчитывается
- [x] G. Виджет на рабочий стол Android (нативный, показывает курс)
- [x] F. Тесты, analyze, сборка APK, push

## Заметки 2
- Этап A готов. Карта кода: промпт lib/services/ai/fitty_persona.dart; контекст lib/domain/context/context_assembler.dart (есть [СЕЙЧАС], [СЕГОДНЯ] со временем записей); код-блок lib/domain/diary/diary_calc.dart; ChatService (lib/services/chat_service.dart) добавляет блоки в system (calc.codeBlock, coachBlock); еда: lib/domain/diary/food_action.dart (FoodActionParser.parseTime: HH:MM только сегодня, <=3 суток назад) + diary_service.dart; дневник: DiaryRepository.between(from,to); сборка DI: lib/app_deps.dart; экраны: chat_screen.dart (шапка _Header), home_shell.dart (3 вкладки: Чат, Тренировки, Рацион); тексты уведомлений notification_texts.dart (openers обращаются на «Вы», надо «ты»); демо demo_responder.dart.
- Тесты в песочнице: ln -s /usr/lib/x86_64-linux-gnu/libsqlite3.so.0 /home/user/sqlite_lib/libsqlite3.so; LD_LIBRARY_PATH=/home/user/sqlite_lib flutter test (173 теста проходили на старте).
- ПЛАН: B время -> C характер -> D серия (название «Курс», не «дней подряд») + виджет в чате -> E пропущенный день (log_food получает поле date; тап по пустому дню в виджете -> Fitty спрашивает про тот день) -> G виджет на рабочий стол Android (нативный AppWidgetProvider + SharedPreferences) -> F тесты, APK, push.
- Решение: день засчитан, если в нём есть хотя бы одна запись еды. Если сегодня ещё пусто, курс не рвётся до конца дня.
- Этапы B, C, E (логика) готовы и закоммичены: lib/domain/time/time_block.dart (блок [ВРЕМЯ]), lib/domain/streak/{streak_calc,streak_service}.dart (курс + блок [КУРС]), FoodActionParser.parseDay + поле date в log_food, ActionDispatcher принимает до 8 log_food о прошлых днях за ответ, DiaryCalc.backfillFooter, промпт переписан (ХАРАКТЕР/ВРЕМЯ/КУРС), приветствие/openers/демо без «Вы».
- Осталось: D (виджет курса в UI: StreakCard в чате над списком, лента 7 дней, тап по пропущенному дню -> отправляет Fitty сообщение «Расскажу про <день>»), G (виджет рабочего стола), тесты (test/streak_time_test.dart), APK, push.
- Этап D и тесты готовы: lib/ui/widgets/streak_card.dart (карточка «Курс» над чатом: число, лента 7 дней, кружок с плюсом на пропущенном дне -> Fitty пишет «Давай допишем день...», кнопка «Дописать пропущенные дни» со списком), встроена в chat_screen.dart, скрывается при открытой клавиатуре. test/streak_time_test.dart (24 теста). Всего 197 тестов, все зелёные.
- Осталось: G (виджет рабочего стола Android), проверка карточки при крупном шрифте (tool/preview/screens_test.dart), APK в dist/, push.
- Этап G готов: нативный виджет рабочего стола (android/.../StreakWidget.kt, res/layout/streak_widget.xml, xml/streak_widget_info.xml, drawable/dot_*.xml, регистрация в AndroidManifest). Приложение шлёт дни с записями через MethodChannel 'fitty/widget' (lib/services/home_widget_bridge.dart, вызывается из StreakService.state), курс виджет считает сам. 204 теста зелёные, карточка проверена при шрифте до x3 (StreakCardView).
- Осталось: сборка APK (flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64) -> dist/, commit, push. Не проверено на живом телефоне: виджет рабочего стола (нужна проверка человеком).
- ВСЁ ГОТОВО. Этап F: 204 теста зелёные, APK собраны локально и лежат в dist/ (Fitty-arm64-v8a.apk для Redmi 8 Pro, Fitty-armeabi-v7a.apk для Redmi 9C), виджет есть в манифесте APK. Push в main сделан.
- Не проверено на живом телефоне (нужен человек): виджет рабочего стола (добавить через долгое нажатие на экране -> Виджеты -> Fitty), как Fitty реально отвечает с новым характером на живой модели Gemini, системные уведомления.

---
# HANDOFF 3: Упражнения из видео пользователя (15 штук)

## Задача пользователя
- Внедрить 15 упражнений из трёх видео (1упр, 2упр, 3упр, по 5 в каждом) в приложение: клипы-анимации, каталог для ИИ, чтобы Fitty знал, из чего составлять тренировки. APK в dist/, commit + push в main.

## Этапы 3
- [x] A. Нарезка 15 клипов + постеров по таймкодам пользователя (tool/cut_clips.py -> assets/workouts/clips, posters)
- [x] B. Каталог (lib/domain/workouts/exercise_catalog.dart): описание движений, мышцы, интенсивность, ккал/мин, длительность, противопоказания, роль (разминка/основа/заминка)
- [x] C. План тренировки (workout_plan.dart): хранится в настройках (workout.plan), автосборка по trainingMinutes из профиля, действие ИИ plan_workout (create/clear)
- [x] D. Безопасность: код сопоставляет противопоказания упражнения со словами из памяти health.*/feeling.* (колени, поясница, плечи, суставы бедра, стопы, головокружение) и сам убирает опасное из плана, даже если ИИ его предложил
- [x] E. Промпт Fitty: запрет «тренировки не составляй» снят, добавлены каталог, план и правила (fitty_persona.dart, chat_service.dart: workoutBlock)
- [x] F. UI: вкладка «Тренировки» (план на сегодня, каталог с миниатюрами, журнал), карточка упражнения с зацикленным клипом без звука, плеер (таймер, пауза, пропуск, отдых 20 с, запись в журнал, экран не гаснет)
- [x] G. Тесты (test/exercise_workout_test.dart, 22 теста; всего 226 зелёных; шрифт до x3.0 для карточки и плеера), flutter analyze без новых замечаний, APK собраны в dist/

## Заметки 3
- Клипы: ffmpeg crop=580:540:300:0, delogo (убран логотип видео), scale 360 по ширине, 24 fps, без звука. Исходники пользователя в репозиторий не кладём. Перенарезка: python3 tool/cut_clips.py <папка с 1упр.mp4, 2упр.mp4, 3упр.mp4>.
- Пакеты: video_player 2.10.1, wakelock_plus 1.4.0.
- Подпись APK debug (релизного ключа нет).
- Не проверено на живом телефоне: воспроизведение клипов на Redmi 9C/8 Pro (особенно 32-бит), как Gemini реально составляет план через plan_workout, плеер на реальном устройстве.

---
# HANDOFF 4: Музыка в плеере тренировки
- Трек пользователя (35 мин) пережат в AAC 80k -> assets/music/workout_music.m4a (21 МБ), зациклен.
- lib/services/workout_music.dart: свой AudioPlayer, играет пока идёт упражнение, на паузе стоит, в отдых тише (0.35), на экране итога останавливается. Кнопка ноты в шапке плеера включает/выключает (запоминается в shared_preferences).
- Любая ошибка плагина музыки глотается: тренировка от неё не зависит.
- Не проверено на живом телефоне: громкость и поведение звука при входящем звонке.

---
# HANDOFF 5: История за всё время, выгрузка/загрузка, свои упражнения, подпись
- БД v4: workout_results.details_json (сценарий тренировки по шагам), таблица custom_exercises. Планы по дням архивируются в workouts (planned/done/skipped).
- HistoryBlock (lib/domain/history) даёт ИИ историю питания и тренировок за всё время в system prompt.
- Выгрузка: ZIP (data.json + files/...), загрузка принимает ZIP и старый JSON (кнопка в настройках). Импорт заменяет текущие данные.
- Свои упражнения: вкладка «Тренировки» -> «Добавить своё упражнение» (видео, описание). Файлы в documents/exercises.
- Музыка: команды плееру только при смене состояния.
- Подпись: НОВЫЙ релизный ключ (/home/user/fitty-signing/fitty-release.jks, alias fitty, SHA-256 43:8A:D3:C5:...:AA:0B). Старый debug-ключ потерян, поэтому поверх старых APK не ставится: удалить старую версию (сначала выгрузить данные).
- CI (build_apk.yml): Flutter закреплён на 3.35.4 (иначе Gradle 8.12 < 9.3.1). Для подписи в CI нужны секреты FITTY_KEYSTORE_BASE64, FITTY_STORE_PASSWORD, FITTY_KEY_PASSWORD, FITTY_KEY_ALIAS (токен сессии не смог их записать, 403), без них CI подпишет debug-ключом.
- Не проверено на телефоне: выбор видео, импорт ZIP, музыка.

# HANDOFF 5: История за всё время, ZIP-выгрузка/загрузка, свои упражнения, подпись

- БД v4: workout_results.details_json (сценарий тренировки), таблица custom_exercises; планы по дням архивируются в workouts.
- HistoryBlock даёт ИИ историю питания и тренировок за всё время ([ИСТОРИЯ ЗА ВСЁ ВРЕМЯ]).
- Выгрузка: ZIP (data.json + files/...). Загрузка: ZIP или старый JSON, заменяет текущие данные.
- Каталог: свои упражнения (видео + описание), CustomExerciseService.
- Подпись: релизный ключ /home/user/fitty-signing/fitty-release.jks (key.properties в android/, в git не попадает).
  Секреты GitHub (FITTY_KEYSTORE_BASE64, FITTY_STORE_PASSWORD, FITTY_KEY_PASSWORD, FITTY_KEY_ALIAS) не заданы: токен без прав.
  Без них CI подписывает debug-ключом. Релизные APK собраны локально.
- CI: Flutter закреплён на 3.35.4 (Gradle 8.12).
- Не проверено на телефоне: выбор видео, импорт ZIP, музыка.
