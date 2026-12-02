import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 正文中点击重点词后的查词浮层。
///
/// 移动端是可拖拽底部抽屉；桌面端是有界居中弹层，均可通过点击外部或 ESC 关闭。
Future<void> showReadingLookup(
  BuildContext context,
  String id, {
  String? word,
  bool learned = false,
}) {
  final displayWord = word ?? id;
  final mobile = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (mobile) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ReadingLookupSheet(id: id, learned: learned),
    );
  }
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _ReadingLookupDialog(id: id, learned: learned, title: displayWord),
  );
}

class _ReadingLookupDialog extends StatelessWidget {
  const _ReadingLookupDialog({
    required this.id,
    required this.learned,
    required this.title,
  });

  final String id;
  final bool learned;
  final String title;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final size = MediaQuery.sizeOf(context);
    final maxWidth = (size.width * 0.9).clamp(320.0, 560.0);
    final maxHeight = size.height * 0.82;
    return Semantics(
      label: t.reading.lookupTitle.replaceAll('{word}', title),
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: maxHeight),
          child: CallbackShortcuts(
            bindings: <ShortcutActivator, VoidCallback>{
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  Navigator.of(context).pop(),
            },
            child: Focus(
              autofocus: true,
              child: ReadingLookupSheet(id: id, learned: learned, inset: true),
            ),
          ),
        ),
      ),
    );
  }
}

/// 查词内容。移动端由 [DraggableScrollableSheet] 提供拖拽，桌面端直接放在弹层里。
class ReadingLookupSheet extends ConsumerWidget {
  const ReadingLookupSheet({
    super.key,
    required this.id,
    this.learned = false,
    this.inset = false,
  });

  final String id;
  final bool learned;
  final bool inset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(wordEntryProvider(id));
    return async.when(
      loading: () => const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => SizedBox(
        height: 220,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text('$e', textAlign: TextAlign.center),
          ),
        ),
      ),
      data: (entry) => inset
          ? SingleChildScrollView(child: _content(context, ref, entry))
          : DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.62,
              minChildSize: 0.28,
              maxChildSize: 0.92,
              builder: (_, controller) => SingleChildScrollView(
                controller: controller,
                child: _content(context, ref, entry),
              ),
            ),
    );
  }

  Widget _content(BuildContext context, WidgetRef ref, WordEntry entry) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final source = ref.read(atlasSourceProvider);
    final isLearned =
        ref.watch(progressStreamProvider).value?.cards.containsKey(id) ?? learned;
    final ipa = entry.uk.isNotEmpty ? entry.uk : entry.us;
    final zh = entry.senses.isEmpty ? '' : entry.senses.first.zh;
    final imageUrl = entry.media?.img ?? source.imageUrl(id, thumb: true);

    return Padding(
      padding: EdgeInsets.fromLTRB(20, inset ? 20 : 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 72,
                  height: 72,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: AppColors.goldSoft,
                      child: const Icon(Icons.image_not_supported, size: 28),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.reading.lookupTitle
                          .replaceAll('{word}', entry.w.isEmpty ? id : entry.w),
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    if (ipa.isNotEmpty)
                      Text('/$ipa/', style: const TextStyle(color: AppColors.muted)),
                    if (entry.cefr.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          entry.cefr,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.gold,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            label: t.reading.lookupPronounce,
            container: true,
            child: Tooltip(
              message: t.reading.lookupPronounce,
              child: AudioBar(
                entry: entry,
                audioUrl: (kind) => source.audioUrl(id, kind, entry.m),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (zh.isNotEmpty)
            Text(zh, style: const TextStyle(fontSize: 15, height: 1.55)),
          const SizedBox(height: 12),
          Semantics(
            label: isLearned ? t.reading.lookupLearned : t.reading.lookupUnlearned,
            child: Chip(
              avatar: Icon(
                isLearned ? Icons.check_circle : Icons.circle_outlined,
                size: 16,
                color: isLearned ? AppColors.success : AppColors.muted,
              ),
              label: Text(
                isLearned ? t.reading.lookupLearned : t.reading.lookupUnlearned,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Semantics(
                button: true,
                label: t.reading.lookupCard,
                child: Tooltip(
                  message: t.reading.lookupCard,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      if (context.mounted) showWordDetail(context, id);
                    },
                    icon: const Icon(Icons.open_in_new, size: 16),
                    label: Text(t.reading.lookupCard),
                  ),
                ),
              ),
              const Spacer(),
              Semantics(
                button: true,
                label: t.reading.lookupClose,
                child: Tooltip(
                  message: t.reading.lookupClose,
                  child: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
