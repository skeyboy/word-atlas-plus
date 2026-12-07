import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart' show ExampleSentences;
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 学习初见词卡。
///
/// 音标与 UK/US 发音按钮逐项对照；两条例句各自播放（第 2 条为雅思录音
/// `ex2`），句中单词点按仍走词库统一的查词弹窗。
class LearnIntroCard extends ConsumerWidget {
  const LearnIntroCard({
    super.key,
    required this.word,
    required this.entry,
    required this.onKnown,
  });

  final WordRef word;

  /// 词条可能仍在异步加载，加载完成后由上层重建。
  final WordEntry? entry;

  final VoidCallback onKnown;

  static String _trimIpa(String ipa) {
    var value = ipa.trim();
    while (value.startsWith('/')) {
      value = value.substring(1);
    }
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value.trim();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final theme = Theme.of(context);
    final source = ref.read(atlasSourceProvider);
    // 插画风格与图鉴/词卡统一跟随 AppSettings.illus。
    final illusUrl = ref.watch(
      illusImageUrlProvider((id: word.id, thumb: false)),
    );

    // 词条的媒体位优先；私有词库/降级场景沿用 WordRef 的位标记。
    final effective = entry == null || (entry!.m == 0 && word.media != 0)
        ? entry?.copyWith(m: word.media)
        : entry;
    final media = effective?.m ?? word.media;
    String? audio(String kind) => source.audioUrl(word.id, kind, media);

    // 一个口音只配一条音标与一个按钮：避免「一个 ipa 对 UK/US 两个按钮」
    // 以及第 2 条雅思例句没有播放入口。
    final ipas = <String, String>{};
    final uk = _trimIpa(effective?.uk ?? word.ipa);
    final us = _trimIpa(effective?.us ?? '');
    if (uk.isNotEmpty) ipas['uk'] = uk;
    if (us.isNotEmpty) ipas['us'] = us;
    for (final kind in const ['uk', 'us']) {
      if (audio(kind) != null) ipas.putIfAbsent(kind, () => '');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (MediaFlag.has(media, MediaFlag.img))
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: CachedNetworkImage(
              imageUrl: illusUrl,
              height: 200,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => const SizedBox(height: 200),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          word.word,
          style: theme.textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        if (ipas.isNotEmpty)
          Center(
            child: PronunciationBar(
              key: const ValueKey('intro-pronunciation'),
              ipas: ipas,
              audioUrl: audio,
            ),
          ),
        const SizedBox(height: 16),
        Text(
          word.zh,
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        if (effective != null) ...[
          const SizedBox(height: 16),
          for (final sense in effective.senses)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                [
                  sense.pos,
                  sense.zh,
                  sense.en,
                ].where((e) => e.isNotEmpty).join('  '),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          if (effective.ex.isNotEmpty) ...[
            const SizedBox(height: 8),
            ExampleSentences(entry: effective, limit: 2),
          ],
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: onKnown, child: Text(t.quiz.knownIt)),
      ],
    );
  }
}
