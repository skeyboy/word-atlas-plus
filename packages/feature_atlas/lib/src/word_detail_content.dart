import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';
import 'widgets/example_sentences.dart';
import 'widgets/word_illus_image.dart';

/// 词条详情数据源：按 id 从词库数据块中取词条。
///
/// 从图鉴以外的页面（例如今日一词、星光开场）打开词卡时，图鉴控制器可能尚未
/// 加载完成；这里直接回落到 source 的 index/refs，避免「Atlas not loaded」
/// 让词卡打不开。
final wordEntryProvider = FutureProvider.family<WordEntry, String>((ref, id) async {
  final source = ref.read(atlasSourceProvider);
  final state = ref.watch(atlasControllerProvider).value;
  int? chunkIndexOf(String targetId) {
    if (state != null) {
      for (final r in state.refs) {
        if (r.id == targetId) return r.order ~/ state.info.chunk;
      }
      return null;
    }
    return null;
  }

  var chunkIndex = chunkIndexOf(id);
  if (chunkIndex == null) {
    final refs = await source.loadWordRefs();
    final info = await source.loadIndex();
    for (final r in refs) {
      if (r.id == id) {
        chunkIndex = r.order ~/ info.chunk;
        break;
      }
    }
  }
  if (chunkIndex == null) throw StateError('Word not found: $id');
  final list = await source.loadChunk(chunkIndex);
  for (final entry in list) {
    if (entry.id == id) return entry;
  }
  // 与旧行为一致：数据块内 id 不完全匹配时仍展示同块首条，避免空白词卡。
  if (list.isNotEmpty) return list.first;
  throw StateError('Entry not found: $id');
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
    final hasImage =
        MediaFlag.has(entry.m, MediaFlag.img) || entry.media?.img != null;

    return SingleChildScrollView(
      controller: controller,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showImage && hasImage)
            WordIllusImage(
              id: id,
              // 词条自带媒体地址（私有词库）直接使用，无双风格/缩略图。
              mediaUrl: entry.media?.img,
              // 插画为正方形容器（cover 填满），高度钳到原设定值避免
              // 桌面端出现全宽巨图。
              maxHeight: imageHeight,
            ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(entry.w, style: theme.textTheme.displayLarge),
              ),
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
              Text(
                '${t.word.uk}  ${entry.uk}',
                style: theme.textTheme.bodyMedium,
              ),
              Text(
                '${t.word.us}  ${entry.us}',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
          const SizedBox(height: 12),
          AudioBar(
            entry: entry,
            audioUrl: (kind) => source.audioUrl(id, kind, entry.m),
          ),
          _senses(context, entry.senses, t),
          if (entry.ex.isNotEmpty) ExampleSentences(entry: entry),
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

  Widget _senses(BuildContext context, List<Sense> senses, Translations t) =>
      Padding(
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppPalette.of(context).accentSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              s.pos,
                              style: TextStyle(
                                fontSize: 11,
                                color: AppPalette.of(context).onAccentSoft,
                              ),
                            ),
                          ),
                        Expanded(
                          child: Text(
                            s.zh,
                            style: const TextStyle(height: 1.5),
                          ),
                        ),
                      ],
                    ),
                    if (s.en.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, left: 2),
                        child: Text(
                          s.en,
                          style: TextStyle(
                            height: 1.4,
                            color: AppPalette.of(context).muted,
                          ),
                        ),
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
