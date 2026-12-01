import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'me_controller.dart';

@RoutePage()
class MePage extends ConsumerWidget {
  const MePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final progressAsync = ref.watch(progressStreamProvider);
    final settings = ref.watch(appSettingsProvider);
    final scheduler = ref.watch(fsrsSchedulerProvider);
    final progress = progressAsync.value ?? const Progress();
    final cards = progress.cards.values.toList();
    final actions = ref.read(meActionsProvider.notifier);
    final now = DateTime.now();
    final forecast = List.generate(7, (i) {
      final end = DateTime(now.year, now.month, now.day + i + 1);
      final start = DateTime(now.year, now.month, now.day + i);
      return cards.where((c) => c.due >= start.millisecondsSinceEpoch && c.due < end.millisecondsSinceEpoch).length;
    });
    final maxF = forecast.isEmpty ? 1 : forecast.reduce((a, b) => a > b ? a : b);

    return Scaffold(
      appBar: AppBar(title: Text(t.me.title)),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Row(
              children: [
                Expanded(child: StatCard(value: '${cards.length}', label: t.me.learned)),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    value: '${cards.where(scheduler.isMastered).length}',
                    label: t.me.mastered,
                    color: AppColors.gold,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: StatCard(value: '${progress.days.length}', label: t.me.days)),
              ],
            ),
            const SizedBox(height: 20),
            SectionHeader(title: t.me.settings),
            _settingTile(context, Icons.palette, t.me.theme, settings.theme, [
              'system', 'light', 'dark',
            ], (v) => actions.setTheme(v), label: (v) => switch (v) {
                  'system' => t.theme.system,
                  'light' => t.theme.light,
                  _ => t.theme.dark,
                }),
            _settingTile(context, Icons.record_voice_over, t.me.accent, settings.accent, [
              'uk', 'us',
            ], (v) => actions.setAccent(v), label: (v) => v.toUpperCase()),
            _sliderTile(context, Icons.auto_stories, t.me.dailyNew, settings.dailyNew.toDouble(), 5, 50,
                (v) => actions.setDailyNew(v.round())),
            _sliderTile(context, Icons.psychology, t.me.retention, settings.retention, 0.7, 0.98,
                (v) => actions.setRetention(v)),
            _settingTile(context, Icons.music_note, t.me.ambience, settings.ambience, [
              'off', 'stars', 'rain', 'sea', 'forest', 'fire', 'voyage', 'cafe',
            ], (v) => actions.setAmbience(v), label: (v) => switch (v) {
                  'off' => t.ambience.off,
                  'stars' => t.ambience.stars,
                  'rain' => t.ambience.rain,
                  'sea' => t.ambience.sea,
                  'forest' => t.ambience.forest,
                  'fire' => t.ambience.fire,
                  'voyage' => t.ambience.voyage,
                  _ => t.ambience.cafe,
                }),
            SwitchListTile(
              title: Text(t.word.sentence),
              value: settings.sfx,
              onChanged: actions.setSfx,
            ),
            const SizedBox(height: 16),
            SectionHeader(title: t.me.forecast),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: forecast.map((n) => SizedBox(
                        width: 28,
                        height: 12 + (maxF == 0 ? 0 : n / maxF) * 70,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      )).toList(),
                ),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: const Icon(Icons.download),
              title: Text(t.me.export),
              onTap: () => _export(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.upload),
              title: Text(t.me.import),
              onTap: () => _import(context, ref),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: AppColors.danger),
              title: Text(t.me.reset, style: const TextStyle(color: AppColors.danger)),
              onTap: () => _confirmReset(context, ref),
            ),
            const SizedBox(height: 20),
            Center(child: Text('${t.me.about} · Word Atlas Plus', style: Theme.of(context).textTheme.bodySmall)),
          ],
        ),
      ),
    );
  }

  Widget _settingTile(
    BuildContext context,
    IconData icon,
    String title,
    String value,
    List<String> values,
    Future<void> Function(String) onChanged, {
    String Function(String)? label,
  }) =>
      ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(label?.call(value) ?? value),
        onTap: () => showDialog(
          context: context,
          builder: (_) => SimpleDialog(
            title: Text(title),
            children: values
                .map((v) => SimpleDialogOption(
                      onPressed: () {
                        onChanged(v);
                        Navigator.pop(context);
                      },
                      child: Text(label?.call(v) ?? v),
                    ))
                .toList(),
          ),
        ),
      );

  Widget _sliderTile(BuildContext context, IconData icon, String title, double value, double min, double max,
          Future<void> Function(double) onChanged) =>
      ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Slider(
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      );

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    final store = ref.read(progressStoreProvider);
    final picker = appLocator<BackupFilePicker>();
    await picker.saveJson(store.exportBackup(), 'word-atlas-backup.json');
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('备份已保存')));
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final picker = appLocator<BackupFilePicker>();
    final content = await picker.pickJson();
    if (content == null) return;
    final ok = await ref.read(meActionsProvider.notifier).importBackup(content);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? '已恢复进度' : '备份文件无效')));
    }
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('清除进度'),
        content: const Text('此操作不可恢复，建议先导出备份。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('确定')),
        ],
      ),
    );
    if (ok == true) await ref.read(meActionsProvider.notifier).reset();
  }
}
