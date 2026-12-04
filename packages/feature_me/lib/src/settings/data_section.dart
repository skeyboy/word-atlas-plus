import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../about_page.dart';
import '../me_controller.dart';
import 'backup_import_decision.dart';
import 'backup_version.dart';
import 'settings_format.dart';
import 'settings_widgets.dart';
import '../update/update_controller.dart';
import '../update/update_dialog.dart';

/// ME-09/10/11 数据设置：备份导出/导入、清除进度、关于页入口、
/// 词库 dev 项（仅 kDebugMode）与功能导览。
class DataSection extends ConsumerWidget {
  const DataSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final settings = ref.watch(appSettingsProvider);
    final readOnly = ref.watch(meActionsProvider);

    return Card(
      child: Column(
        children: [
          if (readOnly != ProgressReadOnlyReason.none)
            _ReadOnlyBanner(
              reason: readOnly,
              onDiscard: () => _confirmDiscardReadOnly(context, ref, t),
            ),
          SettingTile(
            icon: Icons.download,
            title: t.me.export,
            onTap: () => _export(context, ref, t),
          ),
          SettingTile(
            icon: Icons.layers,
            title: t.me.exportAll,
            subtitle: t.me.backupAllHint,
            onTap: () => _exportAll(context, ref, t),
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
            icon: Icons.system_update,
            title: t.update.check,
            subtitle: t.update.checkHint,
            onTap: () => _checkUpdate(context, ref, t),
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
            SettingTile(
              icon: Icons.description,
              title: t.me.datasetTemplate,
              onTap: () => _exportTemplate(context, ref, t),
            ),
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

  Future<void> _checkUpdate(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    await ref.read(updateControllerProvider.notifier).check(force: true);
    if (!context.mounted) return;
    final state = ref.read(updateControllerProvider);
    if (state.hasUpdate) {
      await UpdateDialog.show(context, ref);
      return;
    }
    _showTip(
      context,
      state.failure == UpdateFailure.noAsset
          ? t.update.noAsset
          : t.update.upToDate,
      error: state.failure != null,
    );
  }

  void _showTip(BuildContext context, String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppPalette.of(context).danger : null,
      ),
    );
  }

  /// 只读保护下用户要求「以当前版本覆盖」：二次确认后解除保护。
  Future<void> _confirmDiscardReadOnly(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.me.progressReadOnlyDiscard),
        content: Text(t.me.progressReadOnlyDiscardBody),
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
    await ref.read(meActionsProvider.notifier).discardReadOnly();
  }

  /// ME-09 导出：文件名带时间戳；失败捕获异常提示 backupSaveFailed。
  ///
  /// 只读保护下内存进度只是空占位，单库导出必须拒绝：既不产出空备份，
  /// 也不把不可安全解析的原文塞进 progress 段伪装成可导入备份。
  Future<void> _export(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    try {
      final store = ref.read(progressStoreProvider);
      final local = store is LocalProgressStore ? store : null;
      // Dart 不会因 is 检查把 ProgressStore 提升为 ProgressReadOnlyGuard，显式转换。
      final guard = store is ProgressReadOnlyGuard
          ? store as ProgressReadOnlyGuard
          : null;
      final canExport = local != null
          ? local.canExportBackup
          : guard == null ||
                guard.progressReadOnlyReason == ProgressReadOnlyReason.none;
      if (!canExport) {
        if (context.mounted) {
          _showTip(context, t.me.backupReadOnlyExportDetail, error: true);
        }
        return;
      }
      final snapshot = local?.exportBackupSnapshot() ?? store.exportBackup();
      final picker = appLocator<BackupFilePicker>();
      final name = backupFileName(DateTime.now());
      final saved = await picker.saveJson(snapshot, name);
      if (!saved || !context.mounted) return;
      _showTip(context, t.me.backupSaved);
    } catch (_) {
      if (!context.mounted) return;
      _showTip(context, t.me.backupSaveFailed, error: true);
    }
  }

  /// 导出全部词库（分组备份）：文件名前缀 `word-atlas-all-`。
  Future<void> _exportAll(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    try {
      final store = ref.read(progressStoreProvider);
      final picker = appLocator<BackupFilePicker>();
      final name = backupFileName(
        DateTime.now(),
      ).replaceFirst('word-atlas-backup-', 'word-atlas-all-');
      final json = store.exportAllBackups();
      // 版本门禁跳过的词库必须让用户知道：全被跳过时文件即使保存也无法导入，
      // 因此在调用 picker.saveJson 之前短路，绝不产出一份空分组备份。
      final skipped = store is LocalProgressStore
          ? store.lastExportSkippedDatasetIds
          : const <String>[];
      final root = jsonDecode(json) as Map<String, dynamic>;
      final exportedCount = (root['progresses'] as Map?)?.length ?? 0;
      if (exportedCount == 0) {
        if (!context.mounted) return;
        _showTip(context, t.me.backupAllNoneExported, error: true);
        return;
      }
      final saved = await picker.saveJson(json, name);
      if (!saved || !context.mounted) return;
      _showTip(
        context,
        skipped.isEmpty
            ? t.me.backupSaved
            : t.me.backupAllPartialSkipped.replaceAll(
                '{n}',
                '${skipped.length}',
              ),
      );
    } catch (_) {
      if (!context.mounted) return;
      _showTip(context, t.me.backupSaveFailed, error: true);
    }
  }

  /// 导出私有词库模板，便于用户按格式填写。
  Future<void> _exportTemplate(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    final ok = await ref.read(meActionsProvider.notifier).exportTemplate();
    if (!context.mounted) return;
    _showTip(
      context,
      ok ? t.me.backupSaved : t.me.backupSaveFailed,
      error: !ok,
    );
  }

  /// ME-09 导入：先校验 UTF-8 字节数 ≤ 30 MiB，再按结构合法性分流提示。
  Future<void> _import(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    try {
      final picker = appLocator<BackupFilePicker>();
      final content = await picker.pickJson();
      if (content == null || !context.mounted) return;
      if (isBackupTooLarge(utf8.encode(content).length)) {
        _showTip(context, t.me.backupTooLarge, error: true);
        return;
      }
      // 导入前预览备份：非法直接报错；跨词库单库备份需二次确认，
      // 避免用户误以为在恢复当前词库（导入一律并入当前词库）。
      final store = ref.read(progressStoreProvider);
      if (store is LocalProgressStore) {
        final info = store.inspectBackup(content);
        // 版本门禁：由更新 schema 写出的备份直接拦截，引导升级而非换文件。
        final version = backupVersionStatus(content);
        switch (decideBackupImport(info, version: version)) {
          case BackupImportDecision.rejectNewer:
            final v = backupSchemaVersion(content) ?? kProgressSchemaVersion;
            await showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(t.me.backupFromNewerTitle),
                content: Text(
                  t.me.backupFromNewerBody
                      .replaceAll('{version}', '$v')
                      .replaceAll('{current}', '$kProgressSchemaVersion'),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(t.common.confirm),
                  ),
                ],
              ),
            );
            return;
          case BackupImportDecision.reject:
            if (!context.mounted) return;
            _showTip(context, t.me.backupInvalid, error: true);
            return;
          case BackupImportDecision.proceed:
            break;
          case BackupImportDecision.confirmDatasetMismatch:
            final from = _datasetLabel(info.sourceDatasetId ?? '', t);
            final to = _datasetLabel(store.progress.datasetId, t);
            final ok = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(t.me.backupDatasetMismatchTitle),
                content: Text(
                  t.me.backupDatasetMismatchBody
                      .replaceAll('{from}', from)
                      .replaceAll('{to}', to),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: Text(t.me.backupDatasetMismatchCancel),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: Text(t.me.backupDatasetMismatchConfirm),
                  ),
                ],
              ),
            );
            if (ok != true || !context.mounted) return;
        }
        // 分组备份与同库单库备份沿用现有流程。
      }
      final count = await ref
          .read(meActionsProvider.notifier)
          .importBackup(content);
      if (!context.mounted) return;
      if (count == -2) {
        final datasets = ref.read(progressStoreProvider).importedDatasetCount();
        _showTip(
          context,
          t.me.datasetImportedAll.replaceAll('{n}', '$datasets'),
        );
        return;
      }
      _showTip(
        context,
        count >= 0
            ? t.me.backupImported.replaceAll('{n}', '$count')
            : t.me.backupInvalid,
        error: count < 0,
      );
    } catch (_) {
      if (!context.mounted) return;
      _showTip(context, t.me.backupSaveFailed, error: true);
    }
  }

  /// 导入本地词库：先校验结构并收集问题，通过后写入存储并让数据源重载。
  Future<void> _importWordbook(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    try {
      final picker = appLocator<BackupFilePicker>();
      final content = await picker.pickJson();
      if (content == null) return;
      final report = validateWordbook(content);
      final book = report.ok ? AtlasWordbook.tryParse(content) : null;
      if (book == null) {
        if (context.mounted) {
          _showTip(
            context,
            report.issues.isEmpty
                ? t.me.datasetImportFailed
                : _reportText(t, report),
            error: true,
          );
        }
        return;
      }
      await appLocator<WordbookStore>().write(content);
      await appLocator<LocalAtlasSource>().invalidate();
      // 已处于私有词库时 dataset 不变，需手动让数据源与计划重建。
      ref.invalidate(atlasSourceProvider);
      ref.invalidate(examPlanProvider);
      if (!context.mounted) return;
      if (report.issues.isEmpty) {
        _showTip(
          context,
          t.me.datasetImported.replaceAll('{n}', '${book.words.length}'),
        );
        return;
      }
      _showTip(
        context,
        '${_reportOkText(t, report)}；${report.issues.join('；')}',
      );
    } catch (_) {
      if (context.mounted) {
        _showTip(context, t.me.datasetImportFailed, error: true);
      }
    }
  }

  /// 词库 datasetId 的展示名：内置词库用现有 i18n 标签，其余原样展示 id。
  String _datasetLabel(String datasetId, Translations t) {
    if (datasetId == progressDatasetId(datasetOpen)) return t.me.datasetOpen;
    if (datasetId == progressDatasetId(datasetPrivate)) {
      return t.me.datasetPrivate;
    }
    return datasetId;
  }

  /// `{n} 处问题：{issues}` 文案填充。
  String _reportText(Translations t, WordbookReport report) => t
      .me
      .datasetReportIssues
      .replaceAll('{n}', '${report.issues.length}')
      .replaceAll('{issues}', report.issues.join('；'));

  /// `校验通过：{n} 个词，{t} 个话题` 文案填充。
  String _reportOkText(Translations t, WordbookReport report) => t
      .me
      .datasetReportOk
      .replaceAll('{n}', '${report.words}')
      .replaceAll('{t}', '${report.topics}');

  /// 切换词库：成功后提示正在重新加载，切到空词库时提示先导入。
  Future<void> _switchDataset(
    BuildContext context,
    WidgetRef ref,
    Translations t,
    String value,
  ) async {
    try {
      final ok = await ref.read(meActionsProvider.notifier).setDataset(value);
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
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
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
      if (!context.mounted) return;
      _showTip(context, t.me.cleared);
    } catch (e) {
      if (!context.mounted) return;
      _showTip(context, '清除失败：$e', error: true);
    }
  }

  /// ME-05 功能导览：立即重播（宿主在 MaterialApp 上挂了 [TourOverlay]）。
  /// 这里不写 onboarded=false，避免下次启动再弹一次。
  void _retour(WidgetRef ref) {
    ref.read(tourReplayProvider.notifier).replay();
  }
}

/// 只读保护横幅：说明当前进度为何不可写，并给出显式的覆盖入口。
///
/// 沉默的只读比报错更危险——用户会以为新学的词已保存。因此横幅常驻在
/// 数据区顶部，直到用户明确选择覆盖或升级 App。
class _ReadOnlyBanner extends StatelessWidget {
  const _ReadOnlyBanner({required this.reason, required this.onDiscard});

  final ProgressReadOnlyReason reason;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final body = reason == ProgressReadOnlyReason.newerVersion
        ? t.me.progressReadOnlyNewer
        : t.me.progressReadOnlyMalformed;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      decoration: BoxDecoration(
        color: AppPalette.of(context).accentSoft,
        border: Border(
          left: BorderSide(color: AppPalette.of(context).accent, width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.lock_outline,
                size: 18,
                color: AppPalette.of(context).accentText,
              ),
              const SizedBox(width: 8),
              Text(
                t.me.progressReadOnlyTitle,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(body, style: Theme.of(context).textTheme.bodySmall),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onDiscard,
              child: Text(t.me.progressReadOnlyDiscard),
            ),
          ),
        ],
      ),
    );
  }
}
