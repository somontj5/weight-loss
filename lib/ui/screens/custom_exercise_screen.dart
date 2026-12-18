import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'package:weightloss/domain/workouts/custom_exercises.dart';
import 'package:weightloss/domain/workouts/exercise_catalog.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

/// Форма «Своё упражнение»: название, видео и описание человек вводит сам.
/// Возвращает true, если упражнение сохранено.
class CustomExerciseScreen extends StatefulWidget {
  const CustomExerciseScreen({super.key, required this.service, this.initial});

  final CustomExerciseService service;

  /// Если задано, упражнение правится, а не создаётся.
  final Exercise? initial;

  @override
  State<CustomExerciseScreen> createState() => _CustomExerciseScreenState();
}

class _CustomExerciseScreenState extends State<CustomExerciseScreen> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _muscles = TextEditingController();
  final _contra = TextEditingController();
  final _minutes = TextEditingController(text: '3');
  final _kcal = TextEditingController(text: '5');
  ExerciseRole _role = ExerciseRole.main;
  String _intensity = 'средняя';
  String? _video;
  String? _poster;
  bool _saving = false;
  bool _kcalEdited = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.initial;
    if (e != null) {
      _title.text = e.title;
      _desc.text = e.moves.join('\n');
      _muscles.text = e.muscles.join(', ');
      _contra.text = e.contraindications.join('; ');
      _minutes.text = '${e.minutesMax - 2 < 1 ? 1 : e.minutesMax - 2}';
      _kcal.text = '${e.kcalMin}';
      _kcalEdited = true;
      _role = e.role;
      _intensity = e.intensity;
      _video = e.videoPath;
      _poster = e.posterPath;
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _desc, _muscles, _contra, _minutes, _kcal]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickVideo() async {
    final how = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.video_library_rounded),
              title: const Text('Видео из галереи'),
              onTap: () => Navigator.pop(c, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_rounded),
              title: const Text('Снять видео'),
              onTap: () => Navigator.pop(c, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: const Text('Файл из памяти телефона'),
              onTap: () => Navigator.pop(c, 'file'),
            ),
          ],
        ),
      ),
    );
    if (how == null) return;
    String? path;
    try {
      if (how == 'file') {
        final r = await FilePicker.pickFiles(type: FileType.video);
        path = r?.files.single.path;
      } else {
        final x = await ImagePicker().pickVideo(
          source: how == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxDuration: const Duration(minutes: 3),
        );
        path = x?.path;
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Не получилось открыть видео. Проверь доступ к файлам.');
      return;
    }
    if (path != null && mounted) {
      setState(() {
        _video = path;
        _error = null;
      });
    }
  }

  Future<void> _pickPoster() async {
    final r = await FilePicker.pickFiles(type: FileType.image);
    final path = r?.files.single.path;
    if (path != null) setState(() => _poster = path);
  }

  void _setIntensity(String i) {
    setState(() {
      _intensity = i;
      // подставляем типичный расход, пока человек не ввёл свой
      if (!_kcalEdited) {
        _kcal.text = i == 'низкая' ? '3' : i == 'высокая' ? '8' : '5';
      }
    });
  }

  void _addContra(String z) {
    final cur = _contra.text.trim();
    final have = cur.split(';').map((e) => e.trim().toLowerCase());
    if (have.contains(z)) return;
    setState(() => _contra.text = cur.isEmpty ? z : '$cur; $z');
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Напиши название упражнения');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final d = CustomExerciseDraft(
      title: title,
      description: _desc.text,
      role: _role,
      intensity: _intensity,
      minutes: (int.tryParse(_minutes.text.trim()) ?? 3).clamp(1, 60),
      kcalPerMin: (int.tryParse(_kcal.text.trim()) ?? 5).clamp(1, 30),
      muscles: _muscles.text,
      contraindications: _contra.text,
      videoPath: _video,
      posterPath: _poster,
    );
    try {
      final init = widget.initial;
      if (init == null) {
        await widget.service.add(d);
      } else {
        await widget.service.update(init.id, d);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Не удалось сохранить. Проверь, что файлы доступны.';
        });
      }
    }
  }

  static String _name(String path) => path.split(RegExp(r'[\\/]')).last;

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 6),
    child: Text(
      t,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );

  Widget _fileRow({
    required String title,
    required String? path,
    required VoidCallback onPick,
    required VoidCallback onClear,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              path == null ? title : _name(path),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: path == null ? AppColors.textSoft : AppColors.text,
              ),
            ),
          ),
          if (path != null)
            IconButton(
              tooltip: 'Убрать файл',
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded),
            ),
          TextButton(
            onPressed: onPick,
            child: Text(path == null ? 'Выбрать' : 'Другой'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.card,
        elevation: 0,
        title: Text(
          editing ? 'Правка упражнения' : 'Своё упражнение',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _label('Название'),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Например: Приседания у стены',
              ),
            ),
            _label('Видео упражнения'),
            if (_video != null) ...[
              _VideoPreview(key: ValueKey(_video), path: _video!),
              const SizedBox(height: 8),
            ],
            _fileRow(
              title: 'Галерея, камера или файл',
              path: _video,
              icon: Icons.videocam_rounded,
              onPick: _pickVideo,
              onClear: () => setState(() => _video = null),
            ),
            if (_video == null)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Без видео тоже можно: в плеере будет только описание.',
                  style: TextStyle(fontSize: 13, color: AppColors.textSoft),
                ),
              ),
            _label('Обложка (необязательно)'),
            _fileRow(
              title: 'Картинка для списка',
              path: _poster,
              icon: Icons.image_rounded,
              onPick: _pickPoster,
              onClear: () => setState(() => _poster = null),
            ),
            _label('Как делать'),
            TextField(
              controller: _desc,
              minLines: 4,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Каждый шаг с новой строки',
              ),
            ),
            _label('Когда ставить в тренировку'),
            Wrap(
              spacing: 8,
              children: [
                for (final r in ExerciseRole.values)
                  ChoiceChip(
                    label: Text(r.label),
                    selected: _role == r,
                    onSelected: (_) => setState(() => _role = r),
                  ),
              ],
            ),
            _label('Нагрузка'),
            Wrap(
              spacing: 8,
              children: [
                for (final i in const ['низкая', 'средняя', 'высокая'])
                  ChoiceChip(
                    label: Text(i),
                    selected: _intensity == i,
                    onSelected: (_) => _setIntensity(i),
                  ),
              ],
            ),
            _label('Сколько минут делать'),
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '3'),
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final m in const [1, 2, 3, 5, 10])
                  ActionChip(
                    label: Text('$m мин'),
                    onPressed: () => setState(() => _minutes.text = '$m'),
                  ),
              ],
            ),
            _label('Расход, ккал в минуту'),
            TextField(
              controller: _kcal,
              onChanged: (_) => _kcalEdited = true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '5'),
            ),
            _label('Какие мышцы работают (необязательно)'),
            TextField(
              controller: _muscles,
              decoration: const InputDecoration(
                hintText: 'квадрицепсы, ягодичные',
              ),
            ),
            _label('Когда нельзя (необязательно)'),
            TextField(
              controller: _contra,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'боли в коленях; головокружение',
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final z in const [
                  'колени',
                  'поясница',
                  'плечи',
                  'тазобедренные суставы',
                  'стопы',
                  'головокружение',
                ])
                  ActionChip(
                    label: Text(z),
                    avatar: const Icon(Icons.add_rounded, size: 16),
                    onPressed: () => _addContra(z),
                  ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  color: AppColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: _saving ? null : _save,
              child: Text(
                _saving ? 'Сохраняю...' : 'Сохранить',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Небольшой зацикленный просмотр выбранного видео прямо в форме.
class _VideoPreview extends StatefulWidget {
  const _VideoPreview({super.key, required this.path});
  final String path;

  @override
  State<_VideoPreview> createState() => _VideoPreviewState();
}

class _VideoPreviewState extends State<_VideoPreview> {
  VideoPlayerController? _c;
  bool _ok = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.file(
        File(widget.path),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _c = c;
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(0);
      await c.play();
      if (mounted) setState(() => _ok = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final h = MediaQuery.sizeOf(context).height * 0.32;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: h,
        width: double.infinity,
        color: Colors.black,
        alignment: Alignment.center,
        child: _ok && c != null
            ? AspectRatio(
                aspectRatio: c.value.aspectRatio == 0 ? 1 : c.value.aspectRatio,
                child: VideoPlayer(c),
              )
            : Text(
                _failed
                    ? 'Предпросмотр недоступен, видео всё равно сохранится'
                    : 'Загружаю видео...',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
      ),
    );
  }
}
