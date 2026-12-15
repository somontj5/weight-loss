import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import 'package:weightloss/data/db/app_database.dart';
import 'package:weightloss/data/media_store.dart';
import 'package:weightloss/domain/workouts/exercise_catalog.dart';

/// Данные формы «своё упражнение».
class CustomExerciseDraft {
  const CustomExerciseDraft({
    required this.title,
    this.description = '',
    this.role = ExerciseRole.main,
    this.intensity = 'средняя',
    this.minutes = 3,
    this.kcalPerMin = 5,
    this.muscles = '',
    this.contraindications = '',
    this.videoPath,
    this.posterPath,
  });

  final String title;
  final String description;
  final ExerciseRole role;
  final String intensity;
  final int minutes;
  final int kcalPerMin;
  final String muscles;
  final String contraindications;
  final String? videoPath;
  final String? posterPath;
}

/// Свои упражнения человека: видео и описание он загружает сам.
/// Хранятся в БД (таблица custom_exercises), файлы лежат в папке приложения.
class CustomExerciseService {
  CustomExerciseService(this._db, this._media);

  final AppDatabase _db;
  final MediaStore _media;

  /// Меняется при любом изменении: на него подписаны экраны.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  Future<void>? _loading;

  /// Загружает упражнения в каталог один раз; повторные вызовы ждут первую.
  Future<void> ensureLoaded() => _loading ??= reload();

  static String idOf(int id) => 'c$id';

  static ExerciseRole _role(String s) => ExerciseRole.values.firstWhere(
    (r) => r.name == s,
    orElse: () => ExerciseRole.main,
  );

  static List<String> _split(String s, Pattern sep) => [
    for (final x in s.split(sep))
      if (x.trim().isNotEmpty) x.trim(),
  ];

  static Exercise toExercise(CustomExercisesRow r) {
    final min = r.minutes.clamp(1, 60);
    return Exercise(
      id: idOf(r.id),
      video: 0,
      timecode: '',
      title: r.title,
      moves: _split(r.description, '\n'),
      muscles: _split(r.muscles, RegExp(r'[,;]')),
      intensity: r.intensity,
      tempo: 'свой',
      jointLoad: 'не указана',
      contraindications: _split(r.contraindications, ';'),
      kcalMin: r.kcalPerMin,
      kcalMax: r.kcalPerMin,
      minutesMin: (min - 1).clamp(1, 60),
      minutesMax: min + 2,
      role: _role(r.role),
      custom: true,
      videoPath: r.videoPath,
      posterPath: r.posterPath,
    );
  }

  Future<void> reload() async {
    final rows = await (_db.select(
      _db.customExercises,
    )..orderBy([(t) => OrderingTerm.asc(t.id)])).get();
    ExerciseCatalog.setCustom([for (final r in rows) toExercise(r)]);
    revision.value++;
  }

  Future<String?> _copy(String? path, String prefix) async {
    if (path == null || path.isEmpty) return null;
    final dir = await _media.exercisesDir();
    // Файл уже в папке упражнений: не копируем второй раз.
    if (path.startsWith(dir.path)) return path;
    return _media.persistInto(path, dir, prefix: prefix);
  }

  Future<String> add(CustomExerciseDraft d) async {
    final video = await _copy(d.videoPath, 'clip');
    final poster = await _copy(d.posterPath, 'poster');
    final id = await _db
        .into(_db.customExercises)
        .insert(
          CustomExercisesCompanion.insert(
            title: d.title.trim(),
            description: Value(d.description.trim()),
            videoPath: Value(video),
            posterPath: Value(poster),
            role: Value(d.role.name),
            intensity: Value(d.intensity),
            minutes: Value(d.minutes),
            kcalPerMin: Value(d.kcalPerMin),
            muscles: Value(d.muscles.trim()),
            contraindications: Value(d.contraindications.trim()),
            createdAt: DateTime.now(),
          ),
        );
    await reload();
    return idOf(id);
  }

  Future<void> update(String exerciseId, CustomExerciseDraft d) async {
    final id = int.tryParse(exerciseId.substring(1));
    if (id == null) return;
    final old = await (_db.select(
      _db.customExercises,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (old == null) return;
    final video = await _copy(d.videoPath, 'clip');
    final poster = await _copy(d.posterPath, 'poster');
    if (old.videoPath != video) await _media.deleteManaged(old.videoPath);
    if (old.posterPath != poster) await _media.deleteManaged(old.posterPath);
    await (_db.update(_db.customExercises)..where((t) => t.id.equals(id))).write(
      CustomExercisesCompanion(
        title: Value(d.title.trim()),
        description: Value(d.description.trim()),
        videoPath: Value(video),
        posterPath: Value(poster),
        role: Value(d.role.name),
        intensity: Value(d.intensity),
        minutes: Value(d.minutes),
        kcalPerMin: Value(d.kcalPerMin),
        muscles: Value(d.muscles.trim()),
        contraindications: Value(d.contraindications.trim()),
      ),
    );
    await reload();
  }

  Future<void> remove(String exerciseId) async {
    final id = int.tryParse(exerciseId.substring(1));
    if (id == null) return;
    final old = await (_db.select(
      _db.customExercises,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    await (_db.delete(_db.customExercises)..where((t) => t.id.equals(id))).go();
    await _media.deleteManaged(old?.videoPath);
    await _media.deleteManaged(old?.posterPath);
    await reload();
  }
}
