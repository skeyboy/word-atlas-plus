import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'update_controller.dart';
import 'update_dialog.dart';

/// 每天首次启动时执行一次更新检测。
///
/// 放在 MaterialApp.builder 内、TranslationProvider 之下：此时 Translations 可用，
/// 且弹框有合法的 Navigator context。检测本身由 core 的日期键去重，
/// 设置页的手动检测传 force=true 不受此限制。
class UpdateAutoCheck extends ConsumerStatefulWidget {
  const UpdateAutoCheck({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<UpdateAutoCheck> createState() => _UpdateAutoCheckState();
}

class _UpdateAutoCheckState extends ConsumerState<UpdateAutoCheck> {
  bool _started = false;
  String? _shownVersion;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_started || !mounted) return;
      _started = true;
      ref.read(updateControllerProvider.notifier).check();
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(updateControllerProvider, (previous, next) {
      final version = next.release?.version;
      if (version == null || !next.hasUpdate || _shownVersion == version) return;
      _shownVersion = version;
      UpdateDialog.show(context, ref);
    });
    return widget.child;
  }
}
