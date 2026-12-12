import 'package:flutter/material.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

/// Геометрия знака Fitty в единичном квадрате. Ту же геометрию
/// использует скрипт иконки (tool/make_icon.py), чтобы всё совпадало.
class FittyShape {
  static Path apple(Size s) {
    final w = s.width;
    final h = s.height;
    void c(
      Path p,
      double a,
      double b,
      double c1,
      double d,
      double x,
      double y,
    ) => p.cubicTo(w * a, h * b, w * c1, h * d, w * x, h * y);
    final path = Path()..moveTo(w * 0.5, h * 0.31);
    c(path, 0.40, 0.22, 0.15, 0.24, 0.13, 0.50);
    c(path, 0.11, 0.76, 0.29, 0.91, 0.40, 0.91);
    c(path, 0.45, 0.91, 0.48, 0.89, 0.50, 0.89);
    c(path, 0.52, 0.89, 0.55, 0.91, 0.60, 0.91);
    c(path, 0.71, 0.91, 0.89, 0.76, 0.87, 0.50);
    c(path, 0.85, 0.24, 0.60, 0.22, 0.50, 0.31);
    path.close();
    return path;
  }

  static Path leaf(Size s) {
    final w = s.width;
    final h = s.height;
    return Path()
      ..moveTo(w * 0.52, h * 0.29)
      ..cubicTo(w * 0.52, h * 0.13, w * 0.65, h * 0.06, w * 0.82, h * 0.08)
      ..cubicTo(w * 0.83, h * 0.23, w * 0.70, h * 0.31, w * 0.52, h * 0.29)
      ..close();
  }
}

/// Знак Fitty: плоское яблоко с листом. Лицо рисуется только в крупном виде.
class FittyMark extends StatelessWidget {
  const FittyMark({
    super.key,
    this.size = 44,
    this.body = AppColors.accent,
    this.leaf = AppColors.mint,
    this.face = AppColors.primaryDark,
    this.showFace = true,
  });

  final double size;
  final Color body;
  final Color leaf;
  final Color face;
  final bool showFace;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MarkPainter(body, leaf, face, showFace && size >= 30),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.body, this.leaf, this.face, this.showFace);

  final Color body;
  final Color leaf;
  final Color face;
  final bool showFace;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawPath(FittyShape.apple(s), Paint()..color = body);
    canvas.drawPath(FittyShape.leaf(s), Paint()..color = leaf);
    if (!showFace) return;
    final w = s.width;
    final h = s.height;
    final dot = Paint()..color = face;
    canvas.drawCircle(Offset(w * 0.38, h * 0.55), w * 0.045, dot);
    canvas.drawCircle(Offset(w * 0.62, h * 0.55), w * 0.045, dot);
    final smile = Paint()
      ..color = face
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.04;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(w * 0.5, h * 0.63),
        width: w * 0.2,
        height: h * 0.12,
      ),
      0.2,
      2.74,
      false,
      smile,
    );
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) =>
      old.body != body || old.leaf != leaf || old.face != face;
}

/// Круглая плашка со знаком: аватар Fitty в чате и шапке.
class FittyAvatar extends StatelessWidget {
  const FittyAvatar({super.key, this.size = 44, this.background = true});

  final double size;
  final bool background;

  @override
  Widget build(BuildContext context) {
    final mark = FittyMark(size: background ? size * 0.72 : size);
    if (!background) return mark;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      child: mark,
    );
  }
}

/// Слово Fitty: всегда по-английски, фирменным шрифтом.
class FittyWordmark extends StatelessWidget {
  const FittyWordmark({
    super.key,
    this.size = 28,
    this.color = AppColors.primary,
    this.dotColor = AppColors.accent,
  });

  final double size;
  final Color color;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Fitty',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            'Fitty',
            maxLines: 1,
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w800,
              fontSize: size,
              height: 1.0,
              letterSpacing: -size * 0.02,
              color: color,
            ),
          ),
          Padding(
            padding: EdgeInsets.only(left: size * 0.05, bottom: size * 0.12),
            child: Container(
              width: size * 0.17,
              height: size * 0.17,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
