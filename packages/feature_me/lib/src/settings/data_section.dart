import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../about_page.dart';
import '../me_controller.dart';
import 'settings_format.dart';
import 'settings_widgets.dart';

/// ME-09/10/11 数据设置：备份导出/导入、清除进度、关于页入口、
/// 词库 dev 项（仅 kDebugMode）与功能导览。
class DataSection extends ConsumerWidget {
  const DataSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final settings = ref.watch(appSettingsProvider);

    return Card(
      child: Column(
        children: [
          SettingTile(
            icon: Icons.download,
            title: t.me.export,
            onTap: () => _export(context, ref, t),
          ),
          SettingTile(
            icon: Icons.upload,
            title: t.me.import,
            onTap: () => _import(context, ref, t),
          ),
          SettingTile(
            icon: Icons.delete_outline,
            title: t.me.reset,
            destructive: true,
            onTap: () => _confirmReset(context, ref, t),
          ),
          SettingTile(
            icon: Icons.info_outline,
            title: t.me.about,
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                fullscreenDialog: true,
                builder: (_) => const AboutPage(),
              ),
            ),
          ),
          if (kDebugMode) ...[
            ChoiceRow(
              icon: Icons.library_books,
              title: t.me.dataset,
              hint: t.me.datasetHint,
              value: settings.dataset,
              options: [
                ('open', t.me.datasetOpen),
                ('private', t.me.datasetPrivate),
              ],
              onChanged: (v) => ref.read(meActionsProvider.notifier).setDataset(v),
            ),
          ],
          SettingTile(
            icon: Icons.tour,
            title: t.me.tour,
            trailing: TextButton(
              onPressed: () => _retour(context, ref, t),
              child: Text(t.me.tourAgain),
            ),
          ),
        ],
      ),
    );
  }

  void _showTip(BuildContext context, String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? AppColors.danger : null,
    ));
  }

  /// ME-09 导出：文件名带时间戳；失败捕获异常提示 backupSaveFailed。
  Future<void> _export(
      BuildContext context, WidgetRef ref, Translations t) async {
    try {
      final store = ref.read(progressStoreProvider);
      final picker = appLocator<BackupFilePicker>();
      final name = backupFileName(DateTime.now());
      await picker.saveJson(store.exportBackup(), name);
      if (!context.mounted) return;
      _showTip(context, t.me.backupSaved);
    } catch (_) {
      _showTip(context, t.me.backupSaveFailed, error: true);
    }
  }

  /// ME-09 导入：先校验 UTF-8 字节数 ≤ 30 MiB，再按结构合法性分流提示。
  Future<void> _import(
      BuildContext context, WidgetRef ref, Translations t) async {
    try {
      final picker = appLocator<BackupFilePicker>();
      final content = await picker.pickJson();
      if (content == null) return;
      if (isBackupTooLarge(utf8.encode(content).length)) {
        _showTip(context, t.me.backupTooLarge, error: true);
        return;
      }
      final count =
          await ref.read(meActionsProvider.notifier).importBackup(content);
      if (!context.mounted) return;
      _showTip(
        context,
        count >= 0
            ? t.me.backupImported.replaceAll('{n}', '$count')
            : t.me.backupInvalid,
        error: count < 0,
      );
    } catch (_) {
      _showTip(context, t.me.backupSaveFailed, error: true);
    }
  }

  /// 清除进度：二次确认后调用 reset，成功提示 cleared。
  Future<void> _confirmReset(
      BuildContext context, WidgetRef ref, Translations t) async {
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
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(meActionsProvider.notifier).reset();
      _showTip(context, t.me.cleared);
    } catch (e) {
      _showTip(context, '清除失败：$e', error: true);
    }
  }

  /// ME-05 功能导览：仅重置 onboarded 标记并提示下次启动生效；
  /// 宿主尚未实现引导页，这里不假装跳转。
  void _retour(BuildContext context, WidgetRef ref, Translations t) {
    ref.read(meActionsProvider.notifier).setOnboarded(false);
    _showTip(context, '${t.me.tourAgain}：下次启动生效');
  }
}
