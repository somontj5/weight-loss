import 'dart:io';

import 'package:flutter/foundation.dart';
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
      final e = widget.exercise;
      final opts = VideoPlayerOptions(mixWithOthers: true);
      if (e.custom) {
        final path = e.videoPath;
        if (path == null || kIsWeb || !File(path).existsSync()) return;
      }
      final c = e.custom
          ? VideoPlayerController.file(File(e.videoPath!), videoPlayerOptions: opts)
          : VideoPlayerController.asset(e.clipAsset, videoPlayerOptions: opts);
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
    return LayoutBuilder(
      builder: (context, box) {
        // Кадр 3:4 (фигура по центру), но не выше ~42% экрана.
        final maxH = MediaQuery.sizeOf(context).height * 0.42;
        var w = box.maxWidth.isFinite ? box.maxWidth : 252.0;
        var aspect = 252 / 336;
        if (widget.exercise.custom && _ready && c != null) {
          final a = c.value.aspectRatio;
          if (a > 0) aspect = a;
        }
        var h = w / aspect;
        if (h > maxH) {
          h = maxH;
          w = h * aspect;
        }
        return Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            child: SizedBox(
              width: w,
              height: h,
              child: ColoredBox(
                color: AppColors.surface,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _poster(widget.exercise, const SizedBox.shrink()),
                    if (_ready && c != null)
                      FittedBox(
                        fit: widget.exercise.custom ? BoxFit.contain : BoxFit.cover,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(
                          width: c.value.size.width,
                          height: c.value.size.height,
                          child: VideoPlayer(c),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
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
        height: width * 336 / 252,
        child: _poster(
          exercise,
          const ColoredBox(
            color: AppColors.surface,
            child: Center(
              child: Icon(
                Icons.play_circle_outline_rounded,
                color: AppColors.textSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Постер: из assets у встроенных, из файла у своих.
Widget _poster(Exercise e, Widget fallback) {
  if (e.custom) {
    final p = e.posterPath;
    if (p == null || kIsWeb) return fallback;
    return Image.file(
      File(p),
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => fallback,
    );
  }
  return Image.asset(
    e.posterAsset,
    fit: BoxFit.cover,
    errorBuilder: (_, _, _) => fallback,
  );
}
