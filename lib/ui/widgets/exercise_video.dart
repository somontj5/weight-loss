import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'package:weightloss/domain/workouts/exercise_catalog.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

/// Зацикленный клип упражнения без звука. Пока видео грузится (или если
/// оно не запустилось), показывается постер: экран никогда не пустой.
class ExerciseVideo extends StatefulWidget {
  const ExerciseVideo({
    super.key,
    required this.exercise,
    this.paused = false,
    this.borderRadius = 16,
  });

  final Exercise exercise;
  final bool paused;
  final double borderRadius;

  @override
  State<ExerciseVideo> createState() => _ExerciseVideoState();
}

class _ExerciseVideoState extends State<ExerciseVideo> {
  VideoPlayerController? _c;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final c = VideoPlayerController.asset(
        widget.exercise.clipAsset,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _c = c;
      await c.initialize();
      await c.setLooping(true);
      await c.setVolume(0);
      if (!mounted) return;
      if (!widget.paused) await c.play();
      setState(() => _ready = true);
    } catch (_) {
      // нет видеоплагина или файла: остаётся постер
    }
  }

  @override
  void didUpdateWidget(ExerciseVideo old) {
    super.didUpdateWidget(old);
    final c = _c;
    if (c == null || !_ready) return;
    if (old.paused != widget.paused) {
      widget.paused ? c.pause() : c.play();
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: AspectRatio(
        aspectRatio: 360 / 336,
        child: ColoredBox(
          color: AppColors.surface,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                widget.exercise.posterAsset,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
              if (_ready && c != null) VideoPlayer(c),
            ],
          ),
        ),
      ),
    );
  }
}

/// Маленькая картинка-постер упражнения для списков.
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, required this.exercise, this.width = 76});

  final Exercise exercise;
  final double width;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        height: width * 336 / 360,
        child: Image.asset(
          exercise.posterAsset,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const ColoredBox(color: AppColors.surface),
        ),
      ),
    );
  }
}
