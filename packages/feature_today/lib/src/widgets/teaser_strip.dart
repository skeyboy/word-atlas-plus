import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../exam_banner_data.dart';

/// 今日新词缩略图条：最多 5 张 56×56 圆角图，横向排列。
///
/// 图片加载失败（私有词库无插画、断网）时降级为金色底 + 词首字母；
/// 加载中同样以占位块顶上，避免布局跳动。
class TeaserStrip extends ConsumerWidget {
  const TeaserStrip({super.key, required this.ids});

  /// 今日新词 id（顺序即展示顺序），只取前 5 个。
  final List<String> ids;

  static const int _limit = 5;
  static const double _size = 56;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ids.isEmpty) return const SizedBox.shrink();
    final shown = ids.take(_limit).toList(growable: false);
    // 失败降级需要词形：复用今日页已有的全量词表缓存（未就绪时用 id）。
    final refs = ref.watch(wordRefsProvider).value ?? const <WordRef>[];
    final source = ref.read(atlasSourceProvider);

    return SizedBox(
      height: _size,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < shown.length; i++)
              Padding(
                padding: EdgeInsets.only(
                  right: i == shown.length - 1 ? 0 : 10,
                ),
                child: _Thumb(
                  id: shown[i],
                  word: _wordOf(refs, shown[i]),
                  url: source.imageUrl(shown[i], thumb: true),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 线性查一次词表（最多 5 次），避免每次 build 建全量映射。
  static String? _wordOf(List<WordRef> refs, String id) {
    for (final ref in refs) {
      if (ref.id == id) return ref.word;
    }
    return null;
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.id, required this.word, required this.url});

  final String id;
  final String? word;
  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      image: true,
      label: word ?? id,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          url,
          width: TeaserStrip._size,
          height: TeaserStrip._size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _fallback(theme),
          loadingBuilder: (_, child, progress) =>
              progress == null ? child : _placeholder(theme),
        ),
      ),
    );
  }

  /// 无图降级：金色渐变底 + 词首字母。
  Widget _fallback(ThemeData theme) {
    final letter = _initial(word);
    return Container(
      width: TeaserStrip._size,
      height: TeaserStrip._size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.goldSoft, AppColors.gold],
        ),
      ),
      child: Text(
        letter,
        style: theme.textTheme.titleMedium?.copyWith(
          color: AppColors.ink,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  /// 加载中占位：与卡片底色一致，保持尺寸稳定。
  Widget _placeholder(ThemeData theme) => Container(
    width: TeaserStrip._size,
    height: TeaserStrip._size,
    color: theme.colorScheme.outline.withValues(alpha: 0.22),
  );

  static String _initial(String? word) {
    final text = word?.trim() ?? '';
    return text.isEmpty ? '·' : text.substring(0, 1).toUpperCase();
  }
}
