import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:weightloss/app_deps.dart';
import 'package:weightloss/domain/streak/streak_calc.dart';
import 'package:weightloss/domain/streak/streak_service.dart';
import 'package:weightloss/ui/nav.dart';
import 'package:weightloss/ui/providers/chat_provider.dart';
import 'package:weightloss/ui/theme/app_theme.dart';

/// Виджет «Курс»: сколько дней человек вёл рацион, лента последних 7 дней
/// и вход для пропущенных дней: нажал на день, и Fitty спрашивает,
/// что ты ел тогда.
class StreakCard extends StatefulWidget {
  const StreakCard({super.key});

  @override
  State<StreakCard> createState() => _StreakCardState();
}

class _StreakCardState extends State<StreakCard> {
  StreakState _s = StreakState.empty;
  bool _loaded = false;
  StreakService? _service;
  ChatProvider? _chat;
  int _lastMessages = -1;
  bool _collapsed = true;
  static const _prefCollapsed = 'streak_card_collapsed';

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      final v = p.getBool(_prefCollapsed);
      if (v != null && mounted) setState(() => _collapsed = v);
    }).catchError((_) {});
  }

  Future<void> _toggle() async {
    setState(() => _collapsed = !_collapsed);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_prefCollapsed, _collapsed);
    } catch (_) {}
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final deps = context.read<AppDeps>();
    if (_service != deps.streak) {
      _service?.revision.removeListener(_reload);
      _service = deps.streak..revision.addListener(_reload);
      _reload();
    }
    // Новое сообщение в чате: данные могли измениться.
    final chat = context.watch<ChatProvider>();
    _chat = chat;
    if (_lastMessages != chat.messages.length) {
      _lastMessages = chat.messages.length;
      _reload();
    }
  }

  @override
  void dispose() {
    _service?.revision.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final svc = _service;
    if (svc == null) return;
    try {
      final s = await svc.state();
      if (!mounted) return;
      setState(() {
        _s = s;
        _loaded = true;
      });
    } catch (_) {}
  }

  Future<void> _tellAbout(DateTime day) async {
    final chat = _chat;
    if (chat == null) return;
    homeTab.value = 0;
    await chat.postFitty(StreakText.askAboutDay(day, DateTime.now()));
  }

  Future<void> _pickMissed() async {
    if (_s.missedDays.length == 1) {
      await _tellAbout(_s.missedDays.first);
      return;
    }
    final day = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _MissedSheet(days: _s.missedDays),
    );
    if (day != null) await _tellAbout(day);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    // Когда открыта клавиатура, места в чате и так мало.
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    return StreakCardView(
      state: _s,
      onTapDay: _tellAbout,
      onPickMissed: _pickMissed,
      collapsed: _collapsed,
      onToggle: _toggle,
    );
  }
}

/// Только отрисовка карточки: удобно проверять отдельно от базы и чата.
class StreakCardView extends StatelessWidget {
  const StreakCardView({
    super.key,
    required this.state,
    required this.onTapDay,
    required this.onPickMissed,
    this.collapsed = false,
    this.onToggle,
  });

  final bool collapsed;
  final VoidCallback? onToggle;

  final StreakState state;
  final void Function(DateTime day) onTapDay;
  final VoidCallback onPickMissed;

  static const _wdShort = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];

  @override
  Widget build(BuildContext context) {
    final s = state;
    final title = StreakText.title(s);
    final sub = StreakText.subtitle(s);
    return Container(
      width: double.infinity,
      padding:
          EdgeInsets.fromLTRB(16, collapsed ? 6 : 12, 16, collapsed ? 6 : 12),
      decoration: const BoxDecoration(
        color: AppColors.card,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: BorderRadius.circular(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  constraints: const BoxConstraints(minWidth: 52),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color:
                        s.current > 0 ? AppColors.primary : AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${s.current}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                      color: s.current > 0 ? Colors.white : AppColors.textSoft,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: s.atRisk
                                ? AppColors.accentDark
                                : AppColors.textSoft,
                          ),
                        ),
                    ],
                  ),
                ),
                if (onToggle != null)
                  Icon(
                    collapsed
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                    color: AppColors.textSoft,
                  ),
              ],
            ),
          ),
          if (!collapsed) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                for (final d in s.week)
                  Expanded(
                    child: _DayDot(
                      label: _wdShort[d.date.weekday - 1],
                      mark: d,
                      onTap: d.missed ? () => onTapDay(d.date) : null,
                    ),
                  ),
              ],
            ),
            if (s.hasMissed) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: onPickMissed,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.accentDark,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    minimumSize: const Size(48, 40),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  child: Text(
                    s.missedDays.length == 1
                        ? 'Дописать пропущенный день'
                        : 'Дописать пропущенные дни (${s.missedDays.length})',
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _DayDot extends StatelessWidget {
  const _DayDot({required this.label, required this.mark, this.onTap});

  final String label;
  final DayMark mark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final done = mark.done;
    final missed = mark.missed;
    final today = mark.isToday;

    Color fill = Colors.transparent;
    Color line = AppColors.border;
    Widget? inner;
    if (done) {
      fill = AppColors.mint;
      line = AppColors.mint;
      inner = const Icon(Icons.check_rounded, size: 20, color: Colors.white);
    } else if (missed) {
      fill = AppColors.accentSoft;
      line = AppColors.accent;
      inner =
          const Icon(Icons.add_rounded, size: 20, color: AppColors.accentDark);
    } else if (today) {
      line = AppColors.primary;
    }

    return Semantics(
      button: onTap != null,
      label:
          '$label, ${done ? 'записан' : missed ? 'пропущен, нажми, чтобы дописать' : today ? 'сегодня' : 'нет данных'}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: line, width: today ? 2.5 : 1.5),
                ),
                child: inner,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: today ? FontWeight.w800 : FontWeight.w600,
                  color: today ? AppColors.primary : AppColors.textSoft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissedSheet extends StatelessWidget {
  const _MissedSheet({required this.days});
  final List<DateTime> days;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Какой день дописываем?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            const Text(
              'Расскажи Fitty, что ел в этот день, и он засчитается.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textSoft,
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final d in days)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      minVerticalPadding: 10,
                      title: Text(
                        StreakText.dayLabel(d),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.textSoft,
                      ),
                      onTap: () => Navigator.pop(context, d),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Тексты виджета (вынесены, чтобы проверять тестами).
class StreakText {
  static String title(StreakState s) {
    if (s.current == 0) return 'Курс пока не начат';
    return 'Курс: ${s.current} ${StreakCalc.daysWord(s.current)}';
  }

  static String subtitle(StreakState s) {
    if (s.current == 0) {
      return s.todayDone
          ? 'Сегодня записано. Завтра продолжим'
          : 'Запиши сегодняшнюю еду, и курс пойдёт';
    }
    if (s.atRisk) return 'Сегодня ещё пусто. Запиши еду, чтобы не сбиться';
    if (s.best > s.current)
      return 'Лучший курс: ${s.best} ${StreakCalc.daysWord(s.best)}';
    return 'Это твой лучший курс';
  }

  static String dayLabel(DateTime d) {
    final now = DateTime.now();
    final diff = StreakCalc.dayOf(now).difference(StreakCalc.dayOf(d)).inDays;
    final base =
        '${StreakService.dayName(d)}, ${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}';
    if (diff == 1) return 'Вчера, $base';
    return base;
  }

  /// Первая реплика Fitty, когда человек выбрал пропущенный день.
  static String askAboutDay(DateTime day, DateTime now) {
    final diff = StreakCalc.dayOf(now).difference(StreakCalc.dayOf(day)).inDays;
    final when = diff == 1
        ? 'вчера (${StreakService.dayName(day)}, ${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')})'
        : '${StreakService.dayPhrase(day)}';
    return 'Давай допишем день: $when. Расскажи, что ты тогда ел и примерно '
        'во сколько: завтрак, обед, ужин, перекусы. Чего не помнишь, '
        'скажи примерно. Всё, что назовёшь, я запишу, и день засчитается.';
  }
}
