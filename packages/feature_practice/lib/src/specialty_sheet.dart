import 'package:flutter/material.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 专项练习统一弹层：桌面为有界弹窗，移动端为贴底抽屉。
/// 与 feature_atlas 的 showWordLookup 保持一致的表现，可被 ESC / 点击遮罩关闭。
void showSpecialtySheet(
  BuildContext context, {
  required String title,
  required Widget child,
}) {
  final compact = MediaQuery.sizeOf(context).width < Breakpoints.compact;
  final surface = _SpecialtySurface(
    title: title,
    child: child,
    compact: compact,
  );
  if (compact) {
    // 移动端下滑误关会丢失整轮页内作答（进度只存在 drill 的 State 里，
    // 只有最后一题才写全局 progress.drills）；PC 的 Dialog 无此路径。
    // 因此禁用拖拽与遮罩点击关闭，仅保留右上角关闭按钮与系统返回键。
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.92,
        ),
        child: surface,
      ),
    );
    return;
  }
  showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => Dialog(
      clipBehavior: Clip.antiAlias,
      elevation: 8,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 660),
        child: surface,
      ),
    ),
  );
}

class _SpecialtySurface extends StatelessWidget {
  const _SpecialtySurface({
    required this.title,
    required this.child,
    this.compact = false,
  });

  final String title;
  final Widget child;

  /// 贴底抽屉只圆上方两角，避免底部露出遮罩底色。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // 用 Material 而不是带色 Container：ListTile 的水波纹画在最近的
    // Material 上，中间夹一层 DecoratedBox 会把水波纹与背景遮住。
    return Material(
      color: theme.colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.vertical(
        top: const Radius.circular(20),
        bottom: Radius.circular(compact ? 0 : 20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
            child: Row(
              children: [
                Icon(
                  Icons.school_outlined,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(title, style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  tooltip: Translations.of(context).common.close,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(child: child),
        ],
      ),
    );
  }
}
