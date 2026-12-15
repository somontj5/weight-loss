import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:weightloss/data/db/app_database.dart';
import 'package:weightloss/data/media_store.dart';
import 'package:weightloss/data/repositories/data_export_service.dart';
import 'package:weightloss/data/repositories/settings_repository_impl.dart';
import 'package:weightloss/domain/history/history_block.dart';
import 'package:weightloss/domain/workouts/custom_exercises.dart';
import 'package:weightloss/domain/workouts/exercise_catalog.dart';
import 'package:weightloss/domain/workouts/workout_log.dart';
import 'package:weightloss/domain/workouts/workout_plan.dart';
import 'package:weightloss/domain/workouts/workout_runner.dart';
import 'package:weightloss/services/workout_music.dart';

import 'helpers.dart';

void main() {
  var now = DateTime(2026, 3, 10, 20);
  late Env env;
  late WorkoutLog log;
  late WorkoutPlanService svc;
  late Directory root;
  late MediaStore media;

  setUp(() async {
    now = DateTime(2026, 3, 10, 20);
    env = Env(now);
    await env.seedProfile();
    log = WorkoutLog(env.db, env.profiles, clock: () => now);
    root = await Directory.systemTemp.createTemp('fitty_test_');
    media = MediaStore(root: () async => root);
    svc = WorkoutPlanService(
      db: env.db,
      settings: SettingsRepositoryImpl(env.db),
      healthText: () async => '',
      trainingMinutes: () async => 20,
      clock: () => now,
    );
    ExerciseCatalog.setCustom(const []);
  });
  tearDown(() async {
    ExerciseCatalog.setCustom(const []);
    await env.close();
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  group('сценарий тренировки хранится за всё время', () {
    test('сессия пишет упражнения, пропуски и паузы, и читается обратно', () async {
      final plan = WorkoutPlanner.build(minutes: 10, date: now)!;
      final r = WorkoutRunner(plan, clock: () => now, restSec: 0)..start();
      r.tick();
      r.skip(); // первое пропущено
      r.tick();
      r.stopEarly(); // второе не доделано, остальные не начаты
      final s = r.toSession();
      await log.addSession(
        title: s.title,
        startedAt: s.startedAt,
        activeSec: s.activeSec,
        kcal: s.kcal.round(),
        done: s.completedCount,
        skipped: s.skippedCount,
        pauses: s.pausesCount,
        pausedSec: s.pausedSec,
        finishedEarly: s.finishedEarly,
        session: s,
      );
      final e = (await log.all()).single;
      expect(e.session, isNotNull);
      expect(e.session!.logs.length, plan.items.length);
      expect(e.session!.logs.first.status, 'skipped');
      expect(e.session!.logs.first.exerciseId, plan.items.first.id);
      expect(e.finishedEarly, isTrue);
      expect(e.session!.logs.last.status, 'not_started');
      r.dispose();
    });

    test('журнал без лимита: 250 записей возвращаются все', () async {
      for (var i = 0; i < 250; i++) {
        await log.add(
          title: 'Т$i',
          minutes: 10,
          date: now.subtract(Duration(days: i % 50)),
        );
      }
      expect((await log.all()).length, 250);
    });

    test('план остаётся в истории после завтрашнего дня и после «убрать»', () async {
      final plan = WorkoutPlanner.build(minutes: 10, date: DateTime(2026, 3, 10))!;
      await svc.save(plan);
      expect((await svc.history()).single.status, 'planned');

      now = DateTime(2026, 3, 12, 9); // два дня спустя: план не выполнен
      expect(await svc.current(), isNull);
      final h = await svc.history();
      expect(h.length, 1);
      expect(h.single.status, 'skipped');
      expect(h.single.plan.items.map((i) => i.id), plan.items.map((i) => i.id));

      // новый план на сегодня и его выполнение
      final p2 = WorkoutPlanner.build(minutes: 10, date: DateTime(2026, 3, 12))!;
      await svc.save(p2);
      await svc.markDone();
      final h2 = await svc.history();
      expect(h2.length, 2);
      expect(h2.first.status, 'done');
      expect(h2.last.status, 'skipped');

      await svc.clear();
      expect((await svc.history()).first.status, 'done'); // сделанный не понижается
    });

    test('один день: правки плана не плодят записей', () async {
      final plan = WorkoutPlanner.build(minutes: 10, date: DateTime(2026, 3, 10))!;
      await svc.save(plan);
      await svc.addExercise('v1_2');
      await svc.removeAt(0);
      expect((await svc.history()).length, 1);
    });
  });

  group('ИИ получает историю за всё время', () {
    test('блок: питание и тренировки с первого дня, по неделям и месяцам', () async {
      // дневник на полгода назад
      for (var d = 0; d < 180; d += 3) {
        final t = now.subtract(Duration(days: d));
        await env.db.into(env.db.diaryEntries).insert(
          DiaryEntriesCompanion.insert(
            eatenAt: t,
            description: 'Обед',
            createdAt: t,
            kcal: const Value(500),
            offPlan: Value(d % 9 == 0),
          ),
        );
      }
      final plan = WorkoutPlanner.build(minutes: 10, date: now)!;
      for (var d = 0; d < 120; d += 4) {
        final r = WorkoutRunner(plan, clock: () => now, restSec: 0)..start();
        r.tick();
        r.skip();
        r.tick();
        r.stopEarly();
        final s = r.toSession();
        await log.addSession(
          title: 'Тренировка',
          startedAt: now.subtract(Duration(days: d)),
          activeSec: s.activeSec,
          kcal: 40,
          done: s.completedCount,
          skipped: s.skippedCount,
          pauses: 0,
          pausedSec: 0,
          finishedEarly: true,
          session: s,
        );
        r.dispose();
      }
      await svc.save(plan);
      final b = await HistoryBlock(env.db, log, clock: () => now).build();
      expect(b, contains('[ИСТОРИЯ ЗА ВСЁ ВРЕМЯ]'));
      expect(b, contains('Питание: дневник с'));
      expect(b, contains('Раньше, по месяцам'));
      expect(b, contains('Тренировки: журнал с'));
      expect(b, contains('Чаще всего пропускает'));
      expect(b, contains('Планы тренировок за всё время'));
      expect(b, contains('Последние тренировки по шагам'));
      expect(b.length, lessThanOrEqualTo(3700)); // размер ограничен
    });

    test('пустая база: честные пометки', () async {
      final b = await HistoryBlock(env.db, log, clock: () => now).build();
      expect(b, contains('записей в дневнике ещё нет'));
      expect(b, contains('в журнале пока ничего нет'));
    });
  });

  group('свои упражнения', () {
    test('добавление копирует файлы, попадает в каталог и блок ИИ', () async {
      final v = File(p.join(root.path, 'src.mp4'))..writeAsBytesSync([1, 2, 3]);
      final srv = CustomExerciseService(env.db, media);
      final id = await srv.add(
        CustomExerciseDraft(
          title: 'Приседания у стены',
          description: 'Встань к стене\nПрисядь',
          videoPath: v.path,
          contraindications: 'боли в коленях',
        ),
      );
      final e = ExerciseCatalog.byId(id)!;
      expect(e.custom, isTrue);
      expect(e.moves.length, 2);
      expect(File(e.videoPath!).existsSync(), isTrue);
      expect(e.videoPath, isNot(v.path));
      expect(ExerciseCatalog.all.length, 16);
      expect(ExerciseCatalog.aiBlock(), contains('Приседания у стены'));
      expect(ExerciseCatalog.aiBlock(), contains('своё'));

      // безопасность работает и для своих
      expect(
        ExerciseSafety.conflicts(e, ExerciseSafety.groups('болят колени')),
        isNotEmpty,
      );

      await srv.remove(id);
      expect(ExerciseCatalog.byId(id), isNull);
      expect(File(e.videoPath!).existsSync(), isFalse);
    });

    test('после перезапуска упражнения загружаются из базы', () async {
      final srv = CustomExerciseService(env.db, media);
      final id = await srv.add(const CustomExerciseDraft(title: 'Мост'));
      ExerciseCatalog.setCustom(const []);
      expect(ExerciseCatalog.byId(id), isNull);
      await CustomExerciseService(env.db, media).ensureLoaded();
      expect(ExerciseCatalog.byId(id)!.title, 'Мост');
    });

    test('свои упражнения можно ставить в план и план переживает перезапуск', () async {
      final srv = CustomExerciseService(env.db, media);
      final id = await srv.add(const CustomExerciseDraft(title: 'Мост'));
      final err = await svc.addExercise(id);
      expect(err, isNull);
      expect((await svc.current())!.items.single.id, id);
    });
  });

  group('экспорт и импорт', () {
    Future<void> seed() async {
      final photo = File(p.join(root.path, 'photo.jpg'))
        ..writeAsBytesSync([9, 9, 9, 9]);
      final voice = File(p.join(root.path, 'fitty_1700.m4a'))
        ..writeAsBytesSync([7, 7]);
      final clip = File(p.join(root.path, 'clip.mp4'))..writeAsBytesSync([5]);
      await env.conv.addMessage(
        role: 'user',
        body: 'Смотри',
        images: [photo.path],
        audioPath: voice.path,
        audioMs: 1200,
      );
      await env.db.into(env.db.diaryEntries).insert(
        DiaryEntriesCompanion.insert(
          eatenAt: now,
          description: 'Борщ',
          createdAt: now,
          photoPathsJson: Value(jsonEncode([photo.path])),
        ),
      );
      await CustomExerciseService(env.db, media).add(
        CustomExerciseDraft(title: 'Мост', videoPath: clip.path),
      );
      final plan = WorkoutPlanner.build(minutes: 10, date: now)!;
      final r = WorkoutRunner(plan, clock: () => now, restSec: 0)..start();
      r.tick();
      r.skip();
      final s = r.toSession();
      await log.addSession(
        title: s.title,
        startedAt: s.startedAt,
        activeSec: 5,
        kcal: 10,
        done: 0,
        skipped: 1,
        pauses: 0,
        pausedSec: 0,
        finishedEarly: true,
        session: s,
      );
      r.dispose();
    }

    test('ZIP содержит данные, фото, голосовые и видео; файл не удаляется', () async {
      await seed();
      final ex = DataExportService(env.db, media);
      final f = await ex.exportToFile();
      expect(f.path.endsWith('.zip'), isTrue);
      expect(f.existsSync(), isTrue);
      final zip = ZipDecoder().decodeBytes(f.readAsBytesSync());
      final names = zip.files.map((e) => e.name).toList();
      expect(names, contains('data.json'));
      expect(names.where((n) => n.contains('photo.jpg')), isNotEmpty);
      expect(names.where((n) => n.contains('fitty_1700.m4a')), isNotEmpty);
      expect(names.where((n) => n.contains('exercises/')), isNotEmpty);
      final data = jsonDecode(
        utf8.decode(zip.files.firstWhere((e) => e.name == 'data.json').content),
      ) as Map;
      expect(data['formatVersion'], 2);
      final msgs = (data['tables'] as Map)['messages'] as List;
      expect(msgs.single['audioPath'], startsWith('@zip:files/'));
      // старые выгрузки не копятся
      await ex.exportToFile();
      expect((await ex.exportsDir()).listSync().length, 1);
    });

    test('круг: выгрузка, удаление всего, загрузка возвращает всё', () async {
      await seed();
      final ex = DataExportService(env.db, media);
      final f = await ex.exportToFile();
      final saved = File(p.join(Directory.systemTemp.path, 'keep_${now.microsecond}.zip'))
        ..writeAsBytesSync(f.readAsBytesSync());
      addTearDown(() {
        if (saved.existsSync()) saved.deleteSync();
      });

      await ex.wipeEverything();
      expect(await env.conv.recent(), isEmpty);
      expect(Directory(p.join(root.path, 'media')).existsSync(), isFalse);
      expect(File(p.join(root.path, 'fitty_1700.m4a')).existsSync(), isFalse,
          reason: 'голосовые стёрты');

      final res = await ex.importFromFile(saved.path);
      expect(res.rows, greaterThan(5));
      expect(res.files, 3);
      expect(res.missingFiles, 0);
      expect(res.skippedRows, 0);

      final m = (await env.conv.recent()).single;
      expect(m.body, 'Смотри');
      expect(File(m.images.single).existsSync(), isTrue);
      expect(File(m.images.single).readAsBytesSync(), [9, 9, 9, 9]);
      expect(File(m.audioPath!).readAsBytesSync(), [7, 7]);
      final d = await env.db.select(env.db.diaryEntries).getSingle();
      expect(File((jsonDecode(d.photoPathsJson) as List).single as String).existsSync(),
          isTrue);
      final w = (await log.all()).single;
      expect(w.session!.logs.first.status, 'skipped');
      await CustomExerciseService(env.db, media).reload();
      final c = ExerciseCatalog.custom.single;
      expect(File(c.videoPath!).readAsBytesSync(), [5]);
    });

    test('старый JSON (формат 1) тоже загружается', () async {
      await env.conv.addMessage(role: 'user', body: 'привет');
      final ex = DataExportService(env.db, media);
      final data = await ex.buildExport();
      data['formatVersion'] = 1;
      final f = File(p.join(root.path, 'old.json'))
        ..writeAsStringSync(jsonEncode(data));
      await env.db.wipeAll();
      final r = await ex.importFromFile(f.path);
      expect(r.rows, greaterThan(0));
      expect((await env.conv.recent()).single.body, 'привет');
    });

    test('чужой или битый файл отклоняется, данные не страдают', () async {
      await env.conv.addMessage(role: 'user', body: 'моё');
      final ex = DataExportService(env.db, media);
      final bad = File(p.join(root.path, 'bad.json'))
        ..writeAsStringSync('{"hello": 1}');
      await expectLater(ex.importFromFile(bad.path), throwsA(isA<ImportException>()));
      final junk = File(p.join(root.path, 'junk.zip'))
        ..writeAsBytesSync([0x50, 0x4B, 1, 2, 3, 4]);
      await expectLater(ex.importFromFile(junk.path), throwsA(isA<ImportException>()));
      await expectLater(
        ex.importFromFile(p.join(root.path, 'nope.zip')),
        throwsA(isA<ImportException>()),
      );
      expect((await env.conv.recent()).single.body, 'моё');
    });

    test('«Удалить все данные» стирает голосовые, фото, видео и выгрузки', () async {
      final ex = DataExportService(env.db, media);
      final oldVoice = File(p.join(root.path, 'fitty_1699.m4a'))
        ..writeAsBytesSync([1]);
      final other = File(p.join(root.path, 'fitty.sqlite'))..writeAsBytesSync([1]);
      final cache = await Directory.systemTemp.createTemp('fitty_cache_');
      addTearDown(() => cache.deleteSync(recursive: true));
      final img = File(p.join(cache.path, 'x.jpg'))..writeAsBytesSync([1]);
      final saved = await media.persist(img.path);
      expect(File(saved).existsSync(), isTrue);
      await ex.exportToFile();
      await ex.wipeEverything();
      expect(oldVoice.existsSync(), isFalse);
      expect(File(saved).existsSync(), isFalse);
      expect(Directory(p.join(root.path, 'exports')).existsSync(), isFalse);
      expect(other.existsSync(), isTrue, reason: 'файл базы не трогаем');
    });
  });

  group('фото чата в постоянной папке', () {
    test('persist копирует из кэша, повторно не дублирует', () async {
      final cache = await Directory.systemTemp.createTemp('fitty_cache_');
      addTearDown(() => cache.deleteSync(recursive: true));
      final img = File(p.join(cache.path, 'a.jpg'))..writeAsBytesSync([1, 2]);
      final saved = await media.persist(img.path);
      expect(saved, startsWith(root.path));
      expect(File(saved).readAsBytesSync(), [1, 2]);
      img.deleteSync(); // кэш очистили
      expect(File(saved).existsSync(), isTrue);
      expect(await media.persist(saved), saved);
      // нет файла: путь возвращается как есть, отправка не ломается
      expect(await media.persist(p.join(cache.path, 'none.jpg')),
          p.join(cache.path, 'none.jpg'));
    });

    test('старые фото из кэша переносятся при запуске', () async {
      final cache = await Directory.systemTemp.createTemp('fitty_cache_');
      addTearDown(() => cache.deleteSync(recursive: true));
      final img = File(p.join(cache.path, 'old.jpg'))..writeAsBytesSync([4]);
      await env.conv.addMessage(role: 'user', images: [img.path]);
      final n = await DataExportService(env.db, media).migrateLegacyMedia();
      expect(n, 1);
      final m = (await env.conv.recent()).single;
      expect(m.images.single, startsWith(root.path));
      expect(File(m.images.single).readAsBytesSync(), [4]);
    });
  });

  group('музыка тренировки', () {
    test('раннер дёргает setActive каждую секунду, плагин получает команды только при смене', () async {
      final m = CountingMusic();
      for (var i = 0; i < 60; i++) {
        await m.setActive(true);
      }
      expect(m.calls, ['play'], reason: 'работа: одна команда, а не 60');
      for (var i = 0; i < 20; i++) {
        await m.setActive(true, rest: true);
      }
      expect(m.calls, ['play', 'volume'], reason: 'отдых: только громкость');
      await m.setActive(false);
      await m.setActive(false);
      expect(m.calls, ['play', 'volume', 'pause']);
      await m.setActive(true);
      expect(m.calls.last, 'play');
      expect(m.calls.length, 4);
      m.dispose();
    });
  });
}

class CountingMusic extends WorkoutMusic {
  final calls = <String>[];

  @override
  Future<void> applyToPlayer(bool active, bool rest, bool volumeOnly) async {
    calls.add(!active ? 'pause' : (volumeOnly ? 'volume' : 'play'));
  }
}
