import 'package:flutter/material.dart';

/// Плоская крупная кнопка (круглая или скруглённая): сплошной цвет,
/// небольшое «вдавливание» при нажатии. Минимальная зона нажатия 48.
class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.child,
    required this.onTap,
    required this.color,
    this.shadowColor,
    this.size = 48,
    this.circle = true,
    this.width,
    this.radius = 16,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;

  /// Оставлен для совместимости, больше не рисуется.
  final Color? shadowColor;
  final double size;
  final double? width;
  final bool circle;
  final double radius;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final side = widget.size < 48 ? 48.0 : widget.size;
    final w = widget.width ?? side;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _down = true) : null,
      onTapCancel: enabled ? () => setState(() => _down = false) : null,
      onTapUp: enabled ? (_) => setState(() => _down = false) : null,
      onTap: widget.onTap,
      child: SizedBox(
        width: w,
        height: side,
        child: AnimatedScale(
          duration: const Duration(milliseconds: 80),
          scale: _down ? 0.94 : 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: enabled
                  ? widget.color
                  : widget.color.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(
                widget.circle ? side : widget.radius,
              ),
            ),
            child: Center(child: widget.child),
          ),
        ),
      ),
    );
  }
}
