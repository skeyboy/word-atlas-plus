import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';

import 'word_detail_content.dart';

/// 词卡详情：图鉴列表与星图共用。
///
/// 移动端是可拖拽底部抽屉；桌面端是有界居中弹层，均可点击外部或 ESC 关闭。
Future<void> showWordDetail(BuildContext context, String id) {
  final mobile = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (mobile) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WordDetailSheet(id: id),
    );
  }
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _WordDetailDialog(id: id),
  );
}

/// 桌面端词卡详情：有界 Dialog + ESC/外部点击关闭，不出现拖拽手柄。
class _WordDetailDialog extends StatelessWidget {
  const _WordDetailDialog({required this.id});

  final String id;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final size = MediaQuery.sizeOf(context);
    final maxWidth = (size.width * 0.9).clamp(320.0, 720.0);
    final maxHeight = size.height * 0.82;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: t.common.close,
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Flexible(
              child: CallbackShortcuts(
                bindings: <ShortcutActivator, VoidCallback>{
                  const SingleActivator(LogicalKeyboardKey.escape): () =>
                      Navigator.of(context).pop(),
                },
                child: Focus(
                  autofocus: true,
                  child: WordDetailSheet(id: id, inset: true),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WordDetailSheet extends ConsumerWidget {
  const WordDetailSheet({super.key, required this.id, this.inset = false});

  final String id;

  /// 桌面端弹层内直接铺排正文，不使用 [DraggableScrollableSheet] 与拖拽手柄。
  final bool inset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (inset) return WordDetailContent(id: id);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, controller) =>
          WordDetailContent(id: id, controller: controller),
    );
  }
}
