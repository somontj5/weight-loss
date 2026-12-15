import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;
import 'package:weightloss/data/db/app_database.dart';

void main() {
  test('миграция v1 → v2 сохраняет старые данные и добавляет новое', () async {
    // Настоящая база версии 1: как её создала часть 1.
    final raw = sql.sqlite3.openInMemory();
    raw.execute('''
      CREATE TABLE diary_entries (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        eaten_at INTEGER NOT NULL,
        meal TEXT NOT NULL DEFAULT 'snack',
        description TEXT NOT NULL,
        kcal INTEGER NULL,
        protein_g REAL NULL, fat_g REAL NULL, carbs_g REAL NULL,
        photo_paths_json TEXT NOT NULL DEFAULT '[]',
        source TEXT NOT NULL DEFAULT 'chat_text',
        message_id INTEGER NULL,
        created_at INTEGER NOT NULL
      );
      CREATE TABLE notification_schedule (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL, title TEXT NOT NULL,
        body TEXT NOT NULL DEFAULT '',
        minute_of_day INTEGER NOT NULL,
        weekdays_mask INTEGER NOT NULL DEFAULT 127,
        one_off_at INTEGER NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        created_by TEXT NOT NULL DEFAULT 'fitty',
        created_at INTEGER NOT NULL
      );
      CREATE TABLE workout_results (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        workout_id INTEGER NULL,
        started_at INTEGER NOT NULL,
        finished_at INTEGER NULL,
        status TEXT NOT NULL,
        done_exercises INTEGER NOT NULL DEFAULT 0,
        skipped_exercises INTEGER NOT NULL DEFAULT 0,
        pauses INTEGER NOT NULL DEFAULT 0,
        paused_seconds INTEGER NOT NULL DEFAULT 0,
        duration_sec INTEGER NOT NULL DEFAULT 0,
        kcal INTEGER NOT NULL DEFAULT 0,
        note TEXT NULL
      );
      INSERT INTO workout_results (started_at, status, duration_sec, kcal, note)
        VALUES (1700000000, 'completed', 1200, 90, 'Танцы');
      INSERT INTO diary_entries (eaten_at, meal, description, kcal, created_at)
        VALUES (1700000000, 'lunch', 'Борщ', 320, 1700000000);
      INSERT INTO notification_schedule (kind, title, minute_of_day, created_at)
        VALUES ('meal', 'Обед', 780, 1700000000);
      PRAGMA user_version = 1;
    ''');

    final db = AppDatabase(NativeDatabase.opened(raw));
    addTearDown(db.close);

    final e = await db.select(db.diaryEntries).getSingle();
    expect(e.description, 'Борщ');
    expect(e.kcal, 320);
    expect(e.offPlan, isFalse);
    expect(e.note, isNull);

    final n = await db.select(db.notificationSchedule).getSingle();
    expect(n.title, 'Обед');
    expect(n.minuteOfDay, 780);
    expect(n.slot, 'custom');

    // новая таблица работает
    await db.into(db.appSettings).insert(AppSettingsCompanion.insert(
        key: 'activity.level', value: 'light', updatedAt: DateTime(2026)));
    expect((await db.select(db.appSettings).getSingle()).value, 'light');
    expect(AppDatabase.dbSchemaVersion, 4);

    // старая тренировка пережила миграцию, у неё просто нет сценария
    final w = await db.select(db.workoutResults).getSingle();
    expect(w.note, 'Танцы');
    expect(w.detailsJson, isNull);
    await db.into(db.customExercises).insert(
        CustomExercisesCompanion.insert(
            title: 'Свои приседания', createdAt: DateTime(2026)));
    expect((await db.select(db.customExercises).getSingle()).role, 'main');
  });

  test('миграция v3 → v4: сценарий тренировки и свои упражнения', () async {
    final raw = sql.sqlite3.openInMemory();
    final tmp = AppDatabase(NativeDatabase.opened(raw));
    await tmp.customSelect('select 1').get();
    await tmp.customStatement('DROP TABLE custom_exercises');
    await tmp.customStatement(
        'ALTER TABLE workout_results DROP COLUMN details_json');
    await tmp.customStatement(
        "INSERT INTO workout_results (started_at, status, duration_sec, kcal, note) VALUES (1700000000, 'completed', 600, 50, 'Зарядка')");
    await tmp.customStatement('PRAGMA user_version = 3');
    final db = AppDatabase(NativeDatabase.opened(raw));
    addTearDown(db.close);
    final w = await db.select(db.workoutResults).getSingle();
    expect(w.note, 'Зарядка');
    expect(w.kcal, 50);
    expect(w.detailsJson, isNull);
    expect(await db.select(db.customExercises).get(), isEmpty);
  });
}
