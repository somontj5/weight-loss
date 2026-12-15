import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Постоянное хранилище файлов приложения: фото из чата, голосовые, видео
/// своих упражнений. Всё лежит в папке приложения, а не в кэше: система
/// кэш может стереть в любой момент.
class MediaStore {
  MediaStore({Future<Directory> Function()? root})
    : _root = root ?? getApplicationDocumentsDirectory;

  final Future<Directory> Function() _root;
  int _n = 0;

  static final voiceName = RegExp(r'^fitty_\d+\.(m4a|wav|webm|aac|opus)$');

  Future<Directory> _sub(String name) async {
    final d = Directory(p.join((await _root()).path, name));
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  Future<Directory> mediaDir() => _sub('media');
  Future<Directory> exercisesDir() => _sub('exercises');

  Future<Directory> documents() => _root();

  /// Копирует файл в постоянную папку и возвращает новый путь. Если файл уже
  /// лежит в папке приложения (не в кэше), возвращает его же. Если копирование
  /// не удалось, возвращает исходный путь: сообщение всё равно отправится.
  Future<String> persist(String path, {String prefix = 'img'}) async {
    if (kIsWeb || path.isEmpty) return path;
    try {
      final docs = (await _root()).path;
      if (p.isWithin(docs, path)) return path;
      final src = File(path);
      if (!await src.exists()) return path;
      final dir = await mediaDir();
      final ext = p.extension(path);
      final name =
          '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_n++}$ext';
      final dst = File(p.join(dir.path, name));
      await src.copy(dst.path);
      return dst.path;
    } catch (e) {
      if (kDebugMode) debugPrint('persist error: $e');
      return path;
    }
  }

  /// Копирует файл в указанную папку приложения (для видео упражнений).
  /// В отличие от [persist], копирует всегда, если файл не в этой папке.
  Future<String> persistInto(
    String path,
    Directory dir, {
    String prefix = 'f',
  }) async {
    final ext = p.extension(path);
    final name =
        '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_n++}$ext';
    final dst = File(p.join(dir.path, name));
    await File(path).copy(dst.path);
    return dst.path;
  }

  Future<List<String>> persistAll(List<String> paths) async => [
    for (final x in paths) await persist(x),
  ];

  /// Удаляет всё, что приложение хранило: фото, голосовые (в том числе
  /// старые, лежавшие в корне папки), видео своих упражнений, выгрузки.
  Future<void> wipe() async {
    try {
      final docs = await _root();
      for (final name in ['media', 'exercises', 'exports']) {
        final d = Directory(p.join(docs.path, name));
        if (await d.exists()) await d.delete(recursive: true);
      }
      if (await docs.exists()) {
        for (final e in docs.listSync()) {
          if (e is File && voiceName.hasMatch(p.basename(e.path))) {
            try {
              e.deleteSync();
            } catch (_) {}
          }
        }
      }
    } catch (e) {
      if (kDebugMode) debugPrint('media wipe error: $e');
    }
    try {
      final tmp = await getTemporaryDirectory();
      if (await tmp.exists()) {
        for (final e in tmp.listSync()) {
          try {
            e.deleteSync(recursive: true);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// Удаляет один файл, если он лежит в папке приложения.
  Future<void> deleteManaged(String? path) async {
    if (path == null || path.isEmpty || kIsWeb) return;
    try {
      final docs = (await _root()).path;
      if (!p.isWithin(docs, path)) return;
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }
}
