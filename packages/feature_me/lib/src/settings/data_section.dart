import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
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
          SettingTile(
            icon: Icons.file_open,
            title: t.me.datasetImport,
            subtitle: t.me.datasetImportHint,
            onTap: () => _importWordbook(context, ref, t),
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
              onChanged: (v) => _switchDataset(context, ref, t, v),
            ),
          ],
          SettingTile(
            icon: Icons.tour,
            title: t.me.tour,
            trailing: TextButton(
              onPressed: () => _retour(ref),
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

  /// 导入本地词库：解析校验后写入存储，并让本地数据源重新加载。
  Future<void> _importWordbook(
      BuildContext context, WidgetRef ref, Translations t) async {
    try {
      final picker = appLocator<BackupFilePicker>();
      final content = await picker.pickJson();
      if (content == null) return;
      final book = AtlasWordbook.tryParse(content);
      if (book == null) {
        if (context.mounted) {
          _showTip(context, t.me.datasetImportFailed, error: true);
        }
        return;
      }
      await appLocator<WordbookStore>().write(content);
      await appLocator<LocalAtlasSource>().invalidate();
      // 已处于私有词库时 dataset 不变，需手动让数据源与计划重建。
      ref.invalidate(atlasSourceProvider);
      ref.invalidate(examPlanProvider);
      if (!context.mounted) return;
      _showTip(
        context,
        t.me.datasetImported.replaceAll('{n}', '${book.words.length}'),
      );
    } catch (_) {
      if (context.mounted) {
        _showTip(context, t.me.datasetImportFailed, error: true);
      }
    }
  }

  /// 切换词库：成功后提示正在重新加载，切到空词库时提示先导入。
  Future<void> _switchDataset(
      BuildContext context, WidgetRef ref, Translations t, String value) async {
    try {
      final ok =
          await ref.read(meActionsProvider.notifier).setDataset(value);
      if (!context.mounted) return;
      _showTip(
        context,
        ok ? t.me.datasetSwitched : t.me.datasetEmpty,
        error: !ok,
      );
    } catch (e) {
      if (!context.mounted) return;
      _showTip(context, '切换失败：$e', error: true);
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

  /// ME-05 功能导览：立即重播（宿主在 MaterialApp 上挂了 [TourOverlay]）。
  /// 这里不写 onboarded=false，避免下次启动再弹一次。
  void _retour(WidgetRef ref) {
    ref.read(tourReplayProvider.notifier).replay();
  }
}
