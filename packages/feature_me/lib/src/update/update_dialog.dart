import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';

import 'update_controller.dart';

/// 更新弹框：正文用可滚动区域承载 release notes，
/// 避免长更新说明把「稍后 / 更新」按钮挤出屏幕。
class UpdateDialog {
  const UpdateDialog._();

  static Future<void> show(BuildContext context, WidgetRef ref) async {
    final state = ref.read(updateControllerProvider);
    if (!state.hasUpdate) return;
    final t = Translations.of(context);
    final release = state.release!;
    final platform = ref.read(updatePlatformProvider);

    final outcome = await showDialog<UpdateInstallOutcome>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final screen = MediaQuery.of(dialogContext).size;
        return AlertDialog(
          title: Text(t.update.available),
          content: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (screen.height * 0.72).clamp(220.0, 560.0),
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _VersionLine(
                    label: t.update.current,
                    value: state.currentVersion,
                  ),
                  _VersionLine(label: t.update.latest, value: release.version),
                  const SizedBox(height: 12),
                  Text(
                    t.update.notes,
                    style: Theme.of(dialogContext).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    release.notes.trim().isEmpty ? '—' : release.notes,
                    style: Theme.of(dialogContext).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _guide(t, platform),
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, UpdateInstallOutcome.done),
              child: Text(t.update.later),
            ),
            TextButton(
              onPressed: () async {
                await ref
                    .read(updateControllerProvider.notifier)
                    .skipThisVersion();
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext, UpdateInstallOutcome.done);
                }
              },
              child: Text(t.update.skip),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                UpdateInstallOutcome.needsRestart,
              ),
              child: Text(t.update.download),
            ),
          ],
        );
      },
    );

    if (outcome != UpdateInstallOutcome.needsRestart) return;
    if (!context.mounted) return;
    await _runInstall(context, ref, t);
  }

  static Future<void> _runInstall(
    BuildContext context,
    WidgetRef ref,
    Translations t,
  ) async {
    final controller = ref.read(updateControllerProvider.notifier);
    final outcome = await showDialog<UpdateInstallOutcome>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.update.downloading),
        content: _ProgressView(controller: controller, translations: t),
      ),
    );
    if (outcome == null) return;
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          outcome == UpdateInstallOutcome.needsPermission
              ? t.update.permission
              : t.update.check,
        ),
        content: Text(_outcomeText(t, outcome)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(t.common.confirm),
          ),
        ],
      ),
    );
  }

  static String _guide(Translations t, UpdatePlatform platform) {
    switch (platform) {
      case UpdatePlatform.windows:
        return t.update.windowsGuide;
      case UpdatePlatform.macosX64:
      case UpdatePlatform.macosArm64:
        return t.update.macGuide;
      case UpdatePlatform.android:
        return t.update.androidGuide;
      case UpdatePlatform.ios:
        return t.update.iosGuide;
    }
  }

  static String _outcomeText(Translations t, UpdateInstallOutcome outcome) {
    switch (outcome) {
      case UpdateInstallOutcome.done:
        return t.update.upToDate;
      case UpdateInstallOutcome.needsRestart:
        return t.update.done;
      case UpdateInstallOutcome.openedStore:
        return t.update.storeGuide;
      case UpdateInstallOutcome.needsPermission:
        return t.update.permissionDenied;
    }
  }
}

class _VersionLine extends StatelessWidget {
  const _VersionLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: RichText(
        text: TextSpan(
          style: Theme.of(context).textTheme.bodyMedium,
          children: [
            TextSpan(text: '$label：'),
            TextSpan(
              text: value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressView extends ConsumerStatefulWidget {
  const _ProgressView({required this.controller, required this.translations});

  final UpdateController controller;
  final Translations translations;

  @override
  ConsumerState<_ProgressView> createState() => _ProgressViewState();
}

class _ProgressViewState extends ConsumerState<_ProgressView> {
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_install());
  }

  Future<void> _install() async {
    try {
      final result = await widget.controller.install();
      if (mounted) {
        Navigator.pop(context, result);
      }
    } on Object catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(updateControllerProvider);
    if (_error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.translations.update.failed),
          const SizedBox(height: 6),
          Text(_error!, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(widget.translations.common.close),
              ),
              FilledButton(
                onPressed: () {
                  setState(() => _error = null);
                  unawaited(_install());
                },
                child: Text(widget.translations.update.retry),
              ),
            ],
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LinearProgressIndicator(value: state.busy ? state.progress : 1),
        const SizedBox(height: 12),
        Text(
          state.progress < 1
              ? widget.translations.update.downloading
              : widget.translations.update.verifying,
        ),
      ],
    );
  }
}
