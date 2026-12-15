import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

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
    final r = await FilePicker.pickFiles(type: FileType.video);
    final path = r?.files.single.path;
    if (path != null) setState(() => _video = path);
  }

  Future<void> _pickPoster() async {
    final r = await FilePicker.pickFiles(type: FileType.image);
    final path = r?.files.single.path;
    if (path != null) setState(() => _poster = path);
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
            _fileRow(
              title: 'Файл с телефона',
              path: _video,
              icon: Icons.videocam_rounded,
              onPick: _pickVideo,
              onClear: () => setState(() => _video = null),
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
                    onSelected: (_) => setState(() => _intensity = i),
                  ),
              ],
            ),
            _label('Сколько минут делать'),
            TextField(
              controller: _minutes,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '3'),
            ),
            _label('Расход, ккал в минуту'),
            TextField(
              controller: _kcal,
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
