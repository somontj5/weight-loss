import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:weightloss/data/db/app_database.dart';
import 'package:weightloss/data/media_store.dart';

/// Итог загрузки данных из файла.
class ImportResult {
  const ImportResult({
    required this.rows,
    required this.files,
    required this.skippedRows,
    required this.missingFiles,
  });

  final int rows;
  final int files;

  /// Строки, которые не удалось прочитать (повреждены или другой формат).
  final int skippedRows;

  /// Файлы, на которые ссылались данные, но которых нет в архиве
  /// (так бывает у старых выгрузок без фото и голосовых).
  final int missingFiles;
}

class ImportException implements Exception {
  const ImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Выгрузка всех данных одним ZIP (JSON + фото + голосовые + видео своих
/// упражнений), загрузка такого файла обратно и полное удаление.
///
/// Загрузка понимает и новый ZIP, и старый одиночный JSON (формат 1), который
/// делали прошлые версии Fitty.
class DataExportService {
  DataExportService(this._db, [MediaStore? media])
    : _media = media ?? MediaStore();

  final AppDatabase _db;
  final MediaStore _media;

  static const formatVersion = 2;
  static const dataEntry = 'data.json';
  static const _filePrefix = '@zip:';

  // ───────────── что в строках является путём к файлу ─────────────

  /// Применяет [m] ко всем путям файлов внутри строки таблицы.
  static void _mapPaths(
    String table,
    Map<String, dynamic> row,
    String Function(String path, bool exercise) m,
  ) {
    String? single(Object? v, bool ex) =>
        v is String && v.isNotEmpty ? m(v, ex) : null;
    String list(Object? v) {
      if (v is! String || v.isEmpty) return '[]';
      try {
        final l = jsonDecode(v);
        if (l is! List) return v;
        return jsonEncode([
          for (final x in l) x is String && x.isNotEmpty ? m(x, false) : x,
        ]);
      } catch (_) {
        return v;
      }
    }

    switch (table) {
      case 'messages':
        final a = single(row['audioPath'], false);
        if (a != null) row['audioPath'] = a;
        if (row.containsKey('imagesJson')) {
          row['imagesJson'] = list(row['imagesJson']);
        }
      case 'diary_entries':
        if (row.containsKey('photoPathsJson')) {
          row['photoPathsJson'] = list(row['photoPathsJson']);
        }
      case 'custom_exercises':
        final v = single(row['videoPath'], true);
        if (v != null) row['videoPath'] = v;
        final q = single(row['posterPath'], true);
        if (q != null) row['posterPath'] = q;
    }
  }

  // ───────────── выгрузка ─────────────

  /// Данные одним словарём. Если задан [mapPath], пути к файлам заменяются
  /// на то, что он вернёт (так в ZIP попадают ссылки на вложенные файлы).
  Future<Map<String, dynamic>> buildExport({
    String Function(String path, bool exercise)? mapPath,
  }) async {
    final tables = <String, dynamic>{};
    for (final t in _db.allTables) {
      final rows = await _db.select(t).get();
      final out = <Map<String, dynamic>>[];
      for (final r in rows) {
        final j =
            (r as dynamic).toJson(serializer: const ValueSerializer.defaults())
                as Map<String, dynamic>;
        if (mapPath != null) _mapPaths(t.actualTableName, j, mapPath);
        out.add(j);
      }
      tables[t.actualTableName] = out;
    }
    return {
      'app': 'Fitty',
      'formatVersion': formatVersion,
      'schemaVersion': AppDatabase.dbSchemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'tables': tables,
    };
  }

  /// Папка выгрузок. Файл лежит здесь, пока не будет сделана новая выгрузка
  /// или не нажато «Удалить все данные»: так «Поделиться» и сохранение
  /// в «Файлы» успевают его прочитать.
  Future<Directory> exportsDir() async {
    final d = Directory(p.join((await _media.documents()).path, 'exports'));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  /// Собирает ZIP: data.json и все фото, голосовые, видео. Возвращает файл.
  Future<File> exportToFile() async {
    final dir = await exportsDir();
    // Старые выгрузки не копим: в каждой все данные о здоровье.
    for (final e in dir.listSync()) {
      try {
        e.deleteSync(recursive: true);
      } catch (_) {}
    }
    final used = <String, String>{}; // исходный путь -> имя в архиве
    var n = 0;
    String map(String path, bool exercise) {
      if (path.startsWith(_filePrefix)) return path;
      final known = used[path];
      if (known != null) return '$_filePrefix$known';
      if (!File(path).existsSync()) return path;
      final name =
          'files/${exercise ? 'exercises' : 'media'}/${n++}_${p.basename(path)}';
      used[path] = name;
      return '$_filePrefix$name';
    }

    final data = await buildExport(mapPath: map);
    final stamp = DateTime.now().toIso8601String().substring(0, 10);
    final out = File(p.join(dir.path, 'fitty-export-$stamp.zip'));
    final enc = ZipFileEncoder();
    enc.create(out.path);
    try {
      enc.addArchiveFile(
        ArchiveFile.string(
          dataEntry,
          const JsonEncoder.withIndent(' ').convert(data),
        ),
      );
      for (final e in used.entries) {
        await enc.addFile(File(e.key), e.value, ZipFileEncoder.store);
      }
    } finally {
      await enc.close();
    }
    return out;
  }

  // ───────────── загрузка ─────────────

  Future<void> _insert(String table, Map<String, dynamic> j) {
    const mode = InsertMode.insertOrReplace;
    final d = _db;
    switch (table) {
      case 'profiles':
        return d.into(d.profiles).insert(ProfilesRow.fromJson(j), mode: mode);
      case 'profile_history':
        return d
            .into(d.profileHistory)
            .insert(ProfileHistoryRow.fromJson(j), mode: mode);
      case 'goals':
        return d.into(d.goals).insert(GoalsRow.fromJson(j), mode: mode);
      case 'memory_facts':
        return d
            .into(d.memoryFacts)
            .insert(MemoryFactsRow.fromJson(j), mode: mode);
      case 'diet_plans':
        return d
            .into(d.dietPlans)
            .insert(DietPlansRow.fromJson(j), mode: mode);
      case 'diary_entries':
        return d
            .into(d.diaryEntries)
            .insert(DiaryEntriesRow.fromJson(j), mode: mode);
      case 'workouts':
        return d.into(d.workouts).insert(WorkoutsRow.fromJson(j), mode: mode);
      case 'workout_results':
        return d
            .into(d.workoutResults)
            .insert(WorkoutResultsRow.fromJson(j), mode: mode);
      case 'notification_schedule':
        return d
            .into(d.notificationSchedule)
            .insert(NotificationScheduleRow.fromJson(j), mode: mode);
      case 'app_settings':
        return d
            .into(d.appSettings)
            .insert(AppSettingsRow.fromJson(j), mode: mode);
      case 'messages':
        return d.into(d.messages).insert(MessagesRow.fromJson(j), mode: mode);
      case 'conversation_summaries':
        return d
            .into(d.conversationSummaries)
            .insert(ConversationSummariesRow.fromJson(j), mode: mode);
      case 'api_usage':
        return d.into(d.apiUsage).insert(ApiUsageRow.fromJson(j), mode: mode);
      case 'meal_plan_items':
        return d
            .into(d.mealPlanItems)
            .insert(MealPlanItemsRow.fromJson(j), mode: mode);
      case 'custom_exercises':
        return d
            .into(d.customExercises)
            .insert(CustomExercisesRow.fromJson(j), mode: mode);
    }
    throw const ImportException('unknown table');
  }

  /// Загружает данные из файла выгрузки (ZIP или старый JSON). Текущие данные
  /// ЗАМЕНЯЮТСЯ данными из файла. Если файл не подходит, ничего не меняется.
  Future<ImportResult> importFromFile(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const ImportException('Файл не найден');
    }
    final head = await file.openRead(0, 4).fold<List<int>>(
      <int>[],
      (a, b) => a..addAll(b),
    );
    final isZip = head.length >= 2 && head[0] == 0x50 && head[1] == 0x4B;

    Map<String, dynamic> data;
    Archive? zip;
    InputFileStream? input;
    try {
      if (isZip) {
        input = InputFileStream(path);
        zip = ZipDecoder().decodeStream(input);
        final entry = zip.files.where((f) => f.name == dataEntry).firstOrNull;
        if (entry == null) {
          throw const ImportException('В архиве нет данных Fitty');
        }
        data = _decodeJson(entry.content);
      } else {
        data = _decodeJson(await file.readAsBytes());
      }
      return await _import(data, zip);
    } on ImportException {
      rethrow;
    } catch (e, st) {
      debugPrint('import failed: $e\n$st');
      throw const ImportException('Не удалось прочитать файл');
    } finally {
      try {
        await input?.close();
      } catch (_) {}
    }
  }

  static Map<String, dynamic> _decodeJson(List<int> bytes) {
    try {
      var text = utf8.decode(bytes, allowMalformed: true);
      if (text.startsWith('\uFEFF')) text = text.substring(1);
      final m = jsonDecode(text);
      if (m is Map<String, dynamic> &&
          m['app'].toString().toLowerCase() == 'fitty' &&
          m['tables'] is Map) {
        return m;
      }
    } catch (_) {}
    throw const ImportException('Это не файл выгрузки Fitty');
  }

  Future<ImportResult> _import(Map<String, dynamic> data, Archive? zip) async {
    final docs = (await _media.documents()).path;
    final extracted = <String, String>{}; // имя в архиве -> путь на диске
    // Каждая загрузка кладёт файлы в свою подпапку: старые файлы не
    // затираются, пока база не принята.
    final batch = 'imp${DateTime.now().microsecondsSinceEpoch}';
    final written = <String>[];
    var missing = 0;

    try {
      // 1. Файлы из архива на диск.
      if (zip != null) {
        for (final f in zip.files) {
          if (!f.isFile || !f.name.startsWith('files/')) continue;
          final rel = f.name.substring('files/'.length);
          final parts = p.posix.split(rel);
          if (parts.length < 2) continue;
          final dst = p.normalize(
            p.join(docs, parts.first, batch, p.joinAll(parts.skip(1))),
          );
          if (!p.isWithin(docs, dst)) continue; // защита от ../
          await Directory(p.dirname(dst)).create(recursive: true);
          final out = OutputFileStream(dst);
          try {
            f.writeContent(out);
          } finally {
            await out.close();
          }
          written.add(dst);
          extracted[f.name] = dst;
        }
      }

      String map(String path, bool exercise) {
        if (!path.startsWith(_filePrefix)) return path;
        final real = extracted[path.substring(_filePrefix.length)];
        if (real == null) {
          missing++;
          return '';
        }
        return real;
      }

      // 2. Строки в базу одной транзакцией: либо всё, либо ничего.
      var rows = 0;
      var skipped = 0;
      final tables = Map<String, dynamic>.from(data['tables'] as Map);
      await _db.transaction(() async {
        await _db.wipeAll();
        for (final t in _db.allTables) {
          final list = tables[t.actualTableName];
          if (list is! List) continue;
          for (final r in list) {
            if (r is! Map) {
              skipped++;
              continue;
            }
            final j = Map<String, dynamic>.from(r);
            _mapPaths(t.actualTableName, j, map);
            try {
              await _insert(t.actualTableName, j);
              rows++;
            } catch (_) {
              skipped++;
            }
          }
        }
        if (rows == 0 && skipped > 0) {
          throw const ImportException('Не удалось прочитать данные из файла');
        }
      });

      // 3. Прежние файлы, которые больше ни с чем не связаны, убираем.
      await _removeOrphans(docs, extracted.values.toSet());
      return ImportResult(
        rows: rows,
        files: written.length,
        skippedRows: skipped,
        missingFiles: missing,
      );
    } catch (e) {
      for (final w in written) {
        try {
          File(w).deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> _removeOrphans(String docs, Set<String> keep) async {
    for (final name in ['media', 'exercises']) {
      final d = Directory(p.join(docs, name));
      if (!await d.exists()) continue;
      for (final e in d.listSync(recursive: true)) {
        if (e is File && !keep.contains(e.path)) {
          try {
            e.deleteSync();
          } catch (_) {}
        }
      }
    }
    for (final e in Directory(docs).listSync()) {
      if (e is File &&
          MediaStore.voiceName.hasMatch(p.basename(e.path)) &&
          !keep.contains(e.path)) {
        try {
          e.deleteSync();
        } catch (_) {}
      }
    }
  }

  // ───────────── перенос старых фото ─────────────

  /// Прошлые версии хранили фото чата в кэше телефона. Пока файлы ещё живы,
  /// переносим их в постоянную папку и правим ссылки. Безопасно вызывать
  /// при каждом запуске: уже перенесённое пропускается.
  Future<int> migrateLegacyMedia() async {
    var moved = 0;
    try {
      final msgs = await _db.select(_db.messages).get();
      for (final m in msgs) {
        final list = _decodeList(m.imagesJson);
        if (list.isEmpty) continue;
        final next = await _media.persistAll(list);
        var changed = false;
        for (var i = 0; i < list.length; i++) {
          if (list[i] != next[i]) {
            changed = true;
            moved++;
          }
        }
        if (changed) {
          await (_db.update(_db.messages)..where((t) => t.id.equals(m.id)))
              .write(MessagesCompanion(imagesJson: Value(jsonEncode(next))));
        }
      }
      final diary = await _db.select(_db.diaryEntries).get();
      for (final e in diary) {
        final list = _decodeList(e.photoPathsJson);
        if (list.isEmpty) continue;
        final next = await _media.persistAll(list);
        if (!_same(list, next)) {
          await (_db.update(_db.diaryEntries)..where((t) => t.id.equals(e.id)))
              .write(DiaryEntriesCompanion(photoPathsJson: Value(jsonEncode(next))));
        }
      }
    } catch (_) {}
    return moved;
  }

  static List<String> _decodeList(String raw) {
    try {
      final l = jsonDecode(raw);
      return l is List ? l.whereType<String>().toList() : const [];
    } catch (_) {
      return const [];
    }
  }

  static bool _same(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ───────────── удаление ─────────────

  /// Полностью стирает базу, настройки и все сохранённые фото, голосовые,
  /// видео и выгрузки.
  Future<void> wipeEverything() async {
    await _db.wipeAll();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
    } catch (_) {}
    await _media.wipe();
  }
}
