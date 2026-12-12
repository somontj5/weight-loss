import 'dart:async';

import 'package:flutter/material.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

enum BannerKind { info, success, warning, error }

class _Look {
  const _Look(this.bg, this.tile, this.icon, this.title);
  final Color bg;
  final Color tile;
  final IconData icon;
  final String title;
}

_Look _look(BannerKind k) => switch (k) {
  BannerKind.success => const _Look(
    AppColors.primary,
    AppColors.mint,
    Icons.check_rounded,
    'Готово',
  ),
  BannerKind.warning => const _Look(
    AppColors.primary,
    AppColors.gold,
    Icons.priority_high_rounded,
    'Обратите внимание',
  ),
  BannerKind.error => const _Look(
    AppColors.primary,
    AppColors.danger,
    Icons.close_rounded,
    'Не получилось',
  ),
  BannerKind.info => const _Look(
    AppColors.primary,
    AppColors.accent,
    Icons.notifications_rounded,
    'Fitty',
  ),
};

/// Большая плашка-уведомление: тёмная карточка, цветной значок, крупный текст.
class FittyBanner extends StatelessWidget {
  const FittyBanner({
    super.key,
    required this.message,
    this.title,
    this.kind = BannerKind.info,
    this.actionLabel,
    this.onAction,
    this.onClose,
  });

  final String message;
  final String? title;
  final BannerKind kind;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final look = _look(kind);
    // Плашка и так крупная: при огромном системном шрифте не растим её дальше.
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
      ),
      child: _card(look),
    );
  }

  Widget _card(_Look look) {
    return Material(
      color: look.bg,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: look.tile,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(look.icon, color: Colors.white, size: 28),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title ?? look.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      message,
                      style: const TextStyle(
                        color: Color(0xFFE3EDE5),
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                    if (actionLabel != null) ...[
                      const SizedBox(height: 10),
                      GestureDetector(
                        onTap: onAction,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            actionLabel!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (onClose != null)
              IconButton(
                onPressed: onClose,
                tooltip: 'Закрыть',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(
                  Icons.close_rounded,
                  color: Color(0xFFB9CFC1),
                  size: 24,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Показ плашки сверху экрана поверх всего (вместо SnackBar).
class Toast {
  static OverlayEntry? _entry;
  static Timer? _timer;

  static void hide() {
    _timer?.cancel();
    _timer = null;
    _entry?.remove();
    _entry = null;
  }

  static void show(
    BuildContext context,
    String message, {
    String? title,
    BannerKind kind = BannerKind.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 5),
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    hide();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _ToastHost(
        child: FittyBanner(
          message: message,
          title: title,
          kind: kind,
          actionLabel: actionLabel,
          onAction: () {
            hide();
            onAction?.call();
          },
          onClose: hide,
        ),
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    _timer = Timer(duration, () {
      if (_entry == entry) hide();
    });
  }
}

class _ToastHost extends StatefulWidget {
  const _ToastHost({required this.child});
  final Widget child;

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    final curved = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
    return Positioned(
      top: top + 8,
      left: 12,
      right: 12,
      child: FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.4),
            end: Offset.zero,
          ).animate(curved),
          child: widget.child,
        ),
      ),
    );
  }
}
