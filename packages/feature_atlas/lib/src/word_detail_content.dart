import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';

/// 词条详情数据源：按 id 从图鉴数据块中取词条。
/// 原 `word_detail_sheet.dart` 私有 provider，抽到公共正文组件后随之上移。
final wordEntryProvider =
    FutureProvider.family<WordEntry, String>((ref, id) async {
  final state = ref.watch(atlasControllerProvider).value;
  if (state == null) throw StateError('Atlas not loaded');
  final source = ref.read(atlasSourceProvider);
  final wordRef = state.refs.firstWhere((r) => r.id == id);
  final list = await source.loadChunk(wordRef.order ~/ state.info.chunk);
  return list.firstWhere((e) => e.id == id, orElse: () => list.first);
});

/// 词条详情正文（头部图、词条、音标、音频、释义、例句与各分区）。
/// 底部弹层 [WordDetailSheet] 与 morph 详情面板共用，避免两份 UI。
class WordDetailContent extends ConsumerWidget {
  const WordDetailContent({
    super.key,
    required this.id,
    this.controller,
    this.imageHeight = 200,
    this.showImage = true,
  });

  final String id;

  /// 外部滚动控制器；morph 面板传入自己的控制器以独立滚动。
  final ScrollController? controller;

  /// 头部插画高度（morph 面板按 `morphImageRect` 的目标高度传入）。
  final double imageHeight;

  /// 是否渲染头部插画；morph 面板把插画固定在目标矩形上，传 false。
  final bool showImage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final async = ref.watch(wordEntryProvider(id));
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('$e')),
      data: (entry) => _content(context, ref, t, entry),
    );
  }

  Widget _content(
    BuildContext context,
    WidgetRef ref,
    Translations t,
    WordEntry entry,
  ) {
    final source = ref.read(atlasSourceProvider);
    final theme = Theme.of(context);
    final imageUrl = entry.media?.img ?? RemoteAtlasSource.imageUrlStatic(id);
    final hasImage =
        MediaFlag.has(entry.m, MediaFlag.img) || entry.media?.img != null;

    return SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showImage && hasImage)
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: CachedNetworkImage(
                imageUrl: imageUrl,
                width: double.infinity,
                height: imageHeight,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(
                  height: imageHeight,
                  color: AppColors.border,
                  child: const Center(child: CircularProgressIndicator()),
                ),
                errorWidget: (_, __, ___) => SizedBox(height: imageHeight),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: Text(entry.w, style: theme.textTheme.displayLarge)),
              if (entry.cefr.isNotEmpty)
                Chip(
                  label: Text(entry.cefr),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            children: [
              Text('${t.word.uk}  ${entry.uk}', style: theme.textTheme.bodyMedium),
              Text('${t.word.us}  ${entry.us}', style: theme.textTheme.bodyMedium),
            ],
          ),
          const SizedBox(height: 12),
          AudioBar(
            entry: entry,
            audioUrl: (kind) => source.audioUrl(id, kind, entry.m),
          ),
          _senses(entry.senses, t),
          if (entry.ex.isNotEmpty) _examples(entry.ex, t),
          if (entry.col.isNotEmpty) _section(t.word.collocations, entry.col),
          if (entry.fam.isNotEmpty) _section(t.word.family, entry.fam),
          if (entry.syn.isNotEmpty) _section(t.word.synonyms, entry.syn),
          if (entry.ant.isNotEmpty) _section(t.word.antonyms, entry.ant),
          if (entry.tip.isNotEmpty) _section(t.word.tip, [entry.tip]),
          if (entry.note.isNotEmpty) _section(t.word.tip, [entry.note]),
        ],
      ),
    );
  }

  Widget _senses(List<Sense> senses, Translations t) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: t.word.definition),
            ...senses.map(
              (s) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (s.pos.isNotEmpty)
                          Container(
                            margin: const EdgeInsets.only(right: 8, top: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.goldSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              s.pos,
                              style: const TextStyle(fontSize: 11, color: AppColors.ink),
                            ),
                          ),
                        Expanded(child: Text(s.zh, style: const TextStyle(height: 1.5))),
                      ],
                    ),
                    if (s.en.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, left: 2),
                        child: Text(
                          s.en,
                          style: const TextStyle(height: 1.4, color: AppColors.muted),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _examples(List<Example> examples, Translations t) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: t.word.examples),
            ...examples.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.en,
                      style: const TextStyle(height: 1.5, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      e.zh,
                      style: const TextStyle(height: 1.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

  Widget _section(String title, List<String> lines) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title: title),
            ...lines.map(
              (l) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(l, style: const TextStyle(height: 1.5)),
              ),
            ),
          ],
        ),
      );
}
