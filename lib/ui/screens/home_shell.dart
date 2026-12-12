import 'package:flutter/material.dart';

import 'package:weightloss/ui/nav.dart';
import 'package:weightloss/ui/theme/app_theme.dart';
import 'package:weightloss/ui/screens/chat_screen.dart';
import 'package:weightloss/ui/screens/ration_screen.dart';
import 'package:weightloss/ui/screens/workout_log_screen.dart';

/// Нижняя навигация. Сейчас два раздела: чат с Fitty и тренировки.
/// «Диетолог» и «Зрение» добавятся сюда же отдельными вкладками.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = homeTab.value;

  @override
  void initState() {
    super.initState();
    homeTab.addListener(_sync);
  }

  void _sync() {
    if (mounted && _index != homeTab.value) {
      setState(() => _index = homeTab.value);
    }
  }

  @override
  void dispose() {
    homeTab.removeListener(_sync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [ChatScreen(), WorkoutLogScreen(), RationScreen()],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border, width: 1.5)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                _NavItem(
                  icon: Icons.chat_bubble_rounded,
                  label: 'Чат',
                  selected: _index == 0,
                  onTap: () => setState(() => _index = homeTab.value = 0),
                ),
                const SizedBox(width: 8),
                _NavItem(
                  icon: Icons.fitness_center_rounded,
                  label: 'Тренировки',
                  selected: _index == 1,
                  onTap: () => setState(() => _index = homeTab.value = 1),
                ),
                const SizedBox(width: 8),
                _NavItem(
                  icon: Icons.restaurant_menu_rounded,
                  label: 'Рацион',
                  selected: _index == 2,
                  onTap: () => setState(() => _index = homeTab.value = 2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.primarySoft : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.primaryLine : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 26,
                color: selected ? AppColors.primary : AppColors.textSoft,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                textScaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: 1.15),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: selected ? AppColors.primary : AppColors.textSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
