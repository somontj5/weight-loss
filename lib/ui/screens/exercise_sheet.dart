import 'package:flutter/material.dart';

import 'package:weightloss/domain/workouts/exercise_catalog.dart';
import 'package:weightloss/ui/theme/app_theme.dart';
import 'package:weightloss/ui/widgets/exercise_video.dart';

/// Карточка упражнения: видео, как делать, мышцы, нагрузка, противопоказания.
/// Возвращает 'add' («Добавить в план»), а у своих упражнений ещё 'edit'
/// и 'delete'.
Future<String?> showExerciseSheet(
  BuildContext context,
  Exercise e, {
  bool inPlan = false,
  String? blockedNote,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) =>
        ExerciseSheet(exercise: e, inPlan: inPlan, blockedNote: blockedNote),
  );
}

class ExerciseSheet extends StatelessWidget {
  const ExerciseSheet({
    super.key,
    required this.exercise,
    this.inPlan = false,
    this.blockedNote,
  });

  final Exercise exercise;
  final bool inPlan;
  final String? blockedNote;

  @override
  Widget build(BuildContext context) {
    final e = exercise;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExerciseVideo(key: ValueKey(e.id), exercise: e),
            const SizedBox(height: 14),
            Text(
              e.title,
              style: const TextStyle(
                fontSize: 20,
                height: 1.25,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Chip(e.role.label),
                _Chip('нагрузка ${e.intensity}'),
                _Chip('темп ${e.tempo}'),
                _Chip(e.kcalLabel),
                _Chip(e.minutesLabel),
              ],
            ),
            const SizedBox(height: 16),
            if (e.moves.isNotEmpty) const _H('Как делать'),
            for (var i = 0; i < e.moves.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 26,
                      child: Text(
                        '${i + 1}.',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        e.moves[i],
                        style: const TextStyle(fontSize: 15, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            if (e.muscles.isNotEmpty) ...[
              const SizedBox(height: 8),
              const _H('Какие мышцы работают'),
              Text(
                e.muscles.join(', '),
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
            ],
            if (!e.custom) ...[
              const SizedBox(height: 14),
              const _H('Нагрузка на суставы'),
              Text(
                e.jointLoad,
                style: const TextStyle(fontSize: 15, height: 1.35),
              ),
            ],
            const SizedBox(height: 14),
            if (e.contraindications.isNotEmpty) Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.dangerSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Нельзя, если',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.danger,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final c in e.contraindications)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• $c',
                        style: const TextStyle(fontSize: 15, height: 1.35),
                      ),
                    ),
                ],
              ),
            ),
            if (blockedNote != null) ...[
              const SizedBox(height: 10),
              Text(
                blockedNote!,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: AppColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              onPressed: inPlan || blockedNote != null
                  ? null
                  : () => Navigator.pop(context, 'add'),
              child: Text(
                inPlan ? 'Уже в плане' : 'Добавить в план',
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            if (e.custom) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () => Navigator.pop(context, 'edit'),
                      child: const Text(
                        'Изменить',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: AppColors.danger,
                      ),
                      onPressed: () => Navigator.pop(context, 'delete'),
                      child: const Text(
                        'Удалить',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _H extends StatelessWidget {
  const _H(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
    ),
  );
}

class _Chip extends StatelessWidget {
  const _Chip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.primarySoft,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.primaryDark,
      ),
    ),
  );
}
