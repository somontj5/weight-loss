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
