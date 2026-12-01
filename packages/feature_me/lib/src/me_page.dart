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
    final settings = ref.watch(appSettingsProvider);
    final stats = ref.watch(meStatsProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final maxF = stats.forecast.isEmpty ? 0 : stats.forecast.reduce((a, b) => a > b ? a : b);

    return Scaffold(
      appBar: AppBar(title: Text(t.me.title)),
      body: ContentWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Row(
              children: [
                Expanded(child: StatCard(value: '${stats.learned}', label: t.me.learned)),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    value: '${stats.mastered}',
                    label: t.me.mastered,
                    color: AppColors.gold,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    value: '${stats.streak} ${t.me.days}',
                    label: t.me.streak,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: StatCard(value: '${stats.reviews}', label: t.me.reviews)),
                const SizedBox(width: 10),
                Expanded(
                  child: StatCard(
                    value: '${(stats.accuracy * 100).toStringAsFixed(0)}%',
                    label: t.me.accuracy,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: StatCard(value: '${stats.minutes}', label: t.me.minutes)),
              ],
            ),
            const SizedBox(height: 20),
            SectionHeader(title: t.me.settings),
            _settingTile(context, Icons.palette, t.me.theme, settings.theme, [
              'system', 'light', 'dark',
            ], (v) => ref.read(meActionsProvider.notifier).setTheme(v),
                label: (v) => switch (v) {
                      'system' => t.theme.system,
                      'light' => t.theme.light,
                      _ => t.theme.dark,
                    }),
            _settingTile(context, Icons.record_voice_over, t.me.accent, settings.accent, [
              Accent.uk, Accent.us,
            ], (v) => ref.read(meActionsProvider.notifier).setAccent(v),
                label: (v) => v.toUpperCase()),
            _sliderTile(context, Icons.auto_stories, t.me.dailyNew, settings.dailyNew.toDouble(),
                5, 50, '${settings.dailyNew}',
                (v) => ref.read(meActionsProvider.notifier).setDailyNew(v.round())),
            _sliderTile(context, Icons.psychology, t.me.retention, settings.retention, 0.7, 0.98,
                '${(settings.retention * 100).toStringAsFixed(0)}%',
                (v) => ref.read(meActionsProvider.notifier).setRetention(v)),
            _settingTile(context, Icons.music_note, t.me.ambience, settings.ambience, [
              'off', 'stars', 'rain', 'sea', 'forest', 'fire', 'voyage', 'cafe',
            ], (v) => ref.read(meActionsProvider.notifier).setAmbience(v),
                label: (v) => switch (v) {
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
              title: const Text('音效'),
              value: settings.sfx,
              onChanged: (v) => ref.read(meActionsProvider.notifier).setSfx(v),
            ),
            SwitchListTile(
              title: Text(t.quiz.spell),
              value: settings.spell,
              onChanged: (v) => ref.read(meActionsProvider.notifier).setSpell(v),
            ),
            const SizedBox(height: 16),
            SectionHeader(title: t.me.forecast),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < stats.forecast.length; i++)
                      _forecastColumn(today.add(Duration(days: i)), stats.forecast[i], maxF),
                  ],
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
            Center(
              child: Text(
                '${t.me.about} · Word Atlas Plus · ${t.me.version} 1.0.0',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _forecastColumn(DateTime day, int n, int maxF) {
    return Column(
      children: [
        SizedBox(
          width: 28,
          height: 12 + (maxF == 0 ? 0.0 : n / maxF) * 70,
          child: Container(
            decoration: BoxDecoration(
              color: n == 0 ? AppColors.muted.withValues(alpha: 0.3) : AppColors.gold,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text('${day.month}/${day.day}', style: const TextStyle(fontSize: 10)),
      ],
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
                        Navigator.pop(context);
                        onChanged(v);
                      },
                      child: Text(label?.call(v) ?? v),
                    ))
                .toList(),
          ),
        ),
      );

  Widget _sliderTile(BuildContext context, IconData icon, String title, double value, double min,
          double max, String label, Future<void> Function(double) onChanged) =>
      ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
        trailing: Text(label),
      );

  void _showTip(BuildContext context, String message, {bool error = false}) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.danger : null,
    ));
  }

  Future<void> _export(BuildContext context, WidgetRef ref) async {
    try {
      final store = ref.read(progressStoreProvider);
      final picker = appLocator<BackupFilePicker>();
      await picker.saveJson(store.exportBackup(), 'word-atlas-backup.json');
      _showTip(context, '备份已导出');
    } catch (e) {
      _showTip(context, '导出失败：$e', error: true);
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    try {
      final picker = appLocator<BackupFilePicker>();
      final content = await picker.pickJson();
      if (content == null) return;
      final ok = await ref.read(meActionsProvider.notifier).importBackup(content);
      _showTip(context, ok ? '已恢复进度与设置' : '备份文件无效');
    } catch (e) {
      _showTip(context, '导入失败：$e', error: true);
    }
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final t = Translations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.me.reset),
        content: const Text('此操作不可恢复，建议先导出备份。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(t.common.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(t.common.confirm),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await ref.read(meActionsProvider.notifier).reset();
        _showTip(context, '进度已清除');
      } catch (e) {
        _showTip(context, '清除失败：$e', error: true);
      }
    }
  }
}
