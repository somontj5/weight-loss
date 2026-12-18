import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:weightloss/services/ai/fitty_persona.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:weightloss/data/repositories/data_export_service.dart';
import 'package:weightloss/domain/notifications/notification_models.dart';
import 'package:weightloss/domain/notifications/notification_service.dart';
import 'package:weightloss/ui/providers/app_state.dart';
import 'package:weightloss/ui/providers/chat_provider.dart';
import 'package:weightloss/services/ai/key_store.dart';
import 'package:weightloss/ui/screens/profile_edit_screen.dart';
import 'package:weightloss/ui/theme/app_theme.dart';
import 'package:weightloss/ui/widgets/fitty_banner.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  Map<String, int>? _quota;
  NotifPrefs _np = const NotifPrefs();
  bool _permOk = true;

  NotificationService get _notif => context.read<AppState>().deps.notifications;

  Future<void> _loadNotif() async {
    final p = await _notif.prefs();
    final ok = await _notif.gateway.hasPermission();
    if (!mounted) return;
    setState(() {
      _np = p;
      _permOk = ok;
    });
  }

  Future<void> _toggleNotif(bool v) async {
    await _notif.setEnabled(v);
    if (v) {
      final ok = await _notif.ensurePermission(force: true);
      if (!ok) _toast('Уведомления выключены в настройках телефона');
      await _notif.reschedule();
    }
    await _loadNotif();
  }

  Future<void> _setTone(String t) async {
    await _notif.setTone(t);
    await _loadNotif();
  }

  @override
  void initState() {
    super.initState();
    _loadQuota();
    _loadNotif();
  }

  Future<void> _loadQuota() async {
    final app = context.read<AppState>();
    final keys = app.deps.router.allKeys();
    if (keys.isEmpty) {
      if (mounted) setState(() => _quota = null);
      return;
    }
    final q = await app.deps.quota.remainingByModel(
      keyIds: [for (final k in keys) k.id],
    );
    if (mounted) setState(() => _quota = q);
  }

  void _toast(String t) {
    final bad = t.startsWith('Не ') || t.contains('выключены');
    Toast.show(
      context,
      t,
      kind: bad ? BannerKind.warning : BannerKind.success,
      title: bad ? 'Обратите внимание' : 'Готово',
    );
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    try {
      final app = context.read<AppState>();
      final file = await app.deps.exporter.exportToFile();
      // Файл остаётся в папке приложения, пока не сделана новая выгрузка:
      // окно «Поделиться» читает его уже после закрытия этой функции.
      await Share.shareXFiles([
        XFile(file.path, mimeType: 'application/zip'),
      ], subject: 'Fitty: мои данные');
    } catch (_) {
      _toast('Не удалось выгрузить данные');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(
          'Загрузить данные из файла?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Всё, что сейчас есть в приложении, будет заменено данными из файла: профиль, переписка, дневник, тренировки, фото и голосовые. Выбери файл, который ты выгружал из Fitty (ZIP или JSON).',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text(
              'Выбрать файл',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;
    setState(() => _busy = true);
    final app = context.read<AppState>();
    final chat = context.read<ChatProvider>();
    try {
      final r = await app.deps.exporter.importFromFile(path);
      await app.deps.customExercises.reload();
      await app.load();
      await chat.load();
      try {
        await app.deps.notifications.reschedule();
      } catch (_) {}
      final extra = r.missingFiles > 0
          ? ' Часть фото и голосовых в файле отсутствовала (${r.missingFiles}).'
          : '';
      _toast('Загружено: ${r.rows} записей, ${r.files} файлов.$extra');
    } on ImportException catch (e) {
      _toast('Не удалось загрузить: ${e.message}');
    } catch (_) {
      _toast('Не удалось загрузить данные');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text(
          'Удалить все данные?',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Профиль, переписка, память Fitty и история будут стёрты с телефона без возможности восстановления. Сначала можно выгрузить копию.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text(
              'Удалить',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final app = context.read<AppState>();
    final chat = context.read<ChatProvider>();
    final nav = Navigator.of(context);
    try {
      await app.wipeAll();
      chat.reset();
      if (nav.mounted) nav.popUntil((r) => r.isFirst);
    } catch (_) {
      _toast('Не удалось удалить данные');
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editProfile() async {
    final app = context.read<AppState>();
    final initial = app.profile;
    if (initial == null) return;
    final res = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            ProfileEditScreen(initial: initial, initialWeeks: app.goal?.weeks),
      ),
    );
    if (res == true) {
      _toast('Данные обновлены, норма пересчитана');
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final plan = app.plan;
    final p = app.profile;
    final keyList = app.deps.router.allKeys();
    final demo = keyList.isEmpty;
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          'Настройки',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (p != null && plan != null)
            _Card(
              children: [
                Text(
                  p.name.isEmpty ? 'Мой профиль' : p.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${p.weightKg.toStringAsFixed(p.weightKg % 1 == 0 ? 0 : 1)} кг → '
                  '${p.targetWeightKg.toStringAsFixed(p.targetWeightKg % 1 == 0 ? 0 : 1)} кг, '
                  '${plan.kcal} ккал в день',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSoft,
                  ),
                ),
                const SizedBox(height: 12),
                _Btn(
                  'Изменить мои данные',
                  Icons.edit_rounded,
                  _editProfile,
                  enabled: !_busy,
                ),
              ],
            ),
          const SizedBox(height: 12),
          _Card(
            children: [
              const Text(
                'Напоминания',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Fitty напомнит про завтрак, обед, ужин и подведёт итог дня. Без интернета и без сервера, всё на телефоне.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSoft,
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Присылать напоминания',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                value: _np.enabled,
                onChanged: _toggleNotif,
              ),
              if (_np.enabled && !_permOk)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Телефон не разрешает уведомления. Включите их для Fitty в настройках телефона.',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.danger,
                    ),
                  ),
                ),
              if (_np.enabled) ...[
                const Text(
                  'Тон',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final t in NotifTone.all)
                      ChoiceChip(
                        label: Text(NotifTone.ru(t)),
                        selected: _np.tone == t,
                        onSelected: (_) => _setTone(t),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Не больше ${_np.maxPerDay} в день, ночью не беспокоим. Время подстраивается под ваш режим дня; можно сказать Fitty в чате: «напоминай про обед в 13:30».',
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSoft,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _Card(
            children: [
              const Text(
                'Мои данные',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              const Text(
                'Всё хранится только на этом телефоне. В выгрузку входят переписка, дневник, тренировки, фото, голосовые и свои упражнения с видео. Выгруженный файл можно загрузить обратно, в том числе на новом телефоне.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSoft,
                ),
              ),
              const SizedBox(height: 12),
              _Btn(
                'Выгрузить все данные (ZIP)',
                Icons.ios_share_rounded,
                _export,
                enabled: !_busy,
              ),
              const SizedBox(height: 8),
              _Btn(
                'Загрузить данные из файла',
                Icons.download_rounded,
                _import,
                enabled: !_busy,
              ),
              const SizedBox(height: 8),
              _Btn(
                'Удалить все данные',
                Icons.delete_forever_rounded,
                _delete,
                danger: true,
                enabled: !_busy,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Card(
            children: [
              const Text(
                'Fitty и ИИ',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                demo
                    ? 'Демо-режим: ключ Gemini не добавлен, Fitty отвечает заготовками. Добавь ключ ниже (бесплатно в aistudio.google.com).'
                    : 'Ключей: ${keyList.length}. Чем больше ключей, тем больше суммарный лимит. Осталось ответов на сегодня:',
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSoft,
                ),
              ),
              if (_quota != null)
                for (final e in _quota!.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            e.key,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          '${e.value}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 12),
              for (final k in app.deps.keys.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.key_rounded,
                        size: 18,
                        color: AppColors.textSoft,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          k.masked,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Удалить ключ',
                        onPressed: () async {
                          await app.deps.keys.remove(k.secret);
                          await _loadQuota();
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              _Btn(
                'Промт для Fitty (как с тобой говорить)',
                Icons.psychology_alt_rounded,
                _editPrompt,
                enabled: !_busy,
              ),
              const SizedBox(height: 8),
              _Btn(
                'Добавить ключи Gemini',
                Icons.vpn_key_rounded,
                _addKeys,
                enabled: !_busy,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editPrompt() async {
    final app = context.read<AppState>();
    final cur = await app.deps.settings.get(FittyPersona.userPromptKey) ?? '';
    if (!mounted) return;
    final c = TextEditingController(text: cur);
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Промт для Fitty'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Напиши, как Fitty должен с тобой разговаривать и что учитывать: тон, строгость, юмор, темы, твои правила. Это добавляется к его характеру. Формат ответов и правила безопасности остаются прежними.',
                style: TextStyle(fontSize: 14),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: c,
                minLines: 5,
                maxLines: 12,
                maxLength: FittyPersona.userPromptMax,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText:
                      'Например: Говори мягче, без давления. Я вегетарианка. Шути иногда. Напоминай про воду.',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          if (cur.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('Сбросить'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    c.dispose();
    if (res == null || !mounted) return;
    if (res.isEmpty) {
      await app.deps.settings.remove(FittyPersona.userPromptKey);
      _toast('Свой промт убран');
    } else {
      await app.deps.settings.set(FittyPersona.userPromptKey, res);
      _toast('Сохранено, со следующего сообщения Fitty учтёт');
    }
  }

  Future<void> _addKeys() async {
    final app = context.read<AppState>();
    final c = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ключи Gemini'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Вставь один или несколько ключей: каждый с новой строки или через пробел. У каждого ключа свой дневной лимит, они складываются.',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: c,
              minLines: 3,
              maxLines: 8,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                hintText: 'AIzaSy... или AQ.Ab...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Проверить и добавить'),
          ),
        ],
      ),
    );
    c.dispose();
    if (text == null || !mounted) return;
    final found = KeyStore.parse(text);
    if (found.isEmpty) {
      _toast('Ключи не найдены в тексте');
      return;
    }
    setState(() => _busy = true);
    final good = <String>[];
    var bad = 0;
    var unknown = 0;
    for (final k in found) {
      final r = await KeyStore.validate(k);
      if (r == true) {
        good.add(k);
      } else if (r == false && KeyStore.isClassic(k)) {
        bad++;
      } else {
        // сеть или формат ключа не позволили проверить: сохраняем,
        // настоящая проверка случится при первом ответе Fitty
        good.add(k);
        unknown++;
      }
    }
    final added = await app.deps.keys.add(good);
    await _loadQuota();
    if (!mounted) return;
    setState(() => _busy = false);
    _toast(
      [
        'Добавлено: $added',
        if (good.length > added) 'уже были: ${good.length - added}',
        if (bad > 0) 'не подошло: $bad',
        if (unknown > 0) 'без предварительной проверки: $unknown',
      ].join(', '),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: AppColors.border, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );
}

class _Btn extends StatelessWidget {
  const _Btn(
    this.label,
    this.icon,
    this.onTap, {
    this.danger = false,
    this.enabled = true,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool danger;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = danger ? AppColors.danger : AppColors.primary;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.withValues(alpha: 0.4), width: 1.5),
          ),
          child: Row(
            children: [
              Icon(icon, color: c),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(fontWeight: FontWeight.w800, color: c),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
