import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';
import 'word_index.dart';
import 'word_lookup_dialog.dart';

/// 词条详情数据源：按 id 从图鉴数据块中取词条。
/// 原 `word_detail_sheet.dart` 私有 provider，抽到公共正文组件后随之上移。
final wordEntryProvider = FutureProvider.family<WordEntry, String>((
  ref,
  id,
) async {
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
                  color: AppPalette.of(context).border,
                  child: const Center(child: CircularProgressIndicator()),
                ),
                errorWidget: (_, __, ___) => SizedBox(height: imageHeight),
              ),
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
          if (entry.ex.isNotEmpty) _ExamplesSection(entry: entry),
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

/// 例句区：每条例句可单独播放，句中单词点按即弹出查词卡。
///
/// 音频位标记里只有 `ex`（第 1 条）与 `ex2`（第 2 条）两条录音，超出范围或
/// 缺标记的例句不渲染播放按钮，避免点了没声音。
class _ExamplesSection extends ConsumerStatefulWidget {
  const _ExamplesSection({required this.entry});

  final WordEntry entry;

  @override
  ConsumerState<_ExamplesSection> createState() => _ExamplesSectionState();
}

class _ExamplesSectionState extends ConsumerState<_ExamplesSection> {
  final AudioPlayer _player = AudioPlayer();
  int? _playing;

  /// 递增代号：切到另一条例句后，上一条 play() Future 完成时不再复位状态。
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _player.playerStateStream.listen((state) {
      if (!mounted) return;
      if (state.processingState == ProcessingState.completed &&
          _playing != null) {
        setState(() => _playing = null);
      }
    });
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  String _kindOf(int index) => switch (index) {
    0 => 'ex',
    1 => 'ex2',
    _ => '',
  };

  Future<void> _toggle(int index, String url) async {
    final generation = ++_generation;
    if (_playing == index) {
      setState(() => _playing = null);
      await _player.stop();
      return;
    }
    setState(() => _playing = index);
    try {
      await _player.setUrl(url);
      if (!mounted || generation != _generation) return;
      await _player.play();
    } catch (_) {
      // 忽略：网络或解码失败时只复位图标，不做额外提示。
    }
    if (!mounted || generation != _generation) return;
    setState(() => _playing = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final index = ref.watch(wordFormIndexProvider);
    final source = ref.read(atlasSourceProvider);
    final entry = widget.entry;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: t.word.examples),
          for (var i = 0; i < entry.ex.length; i++)
            _exampleRow(context, entry, i, index, source),
          if (index.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                t.lookup.tapHint,
                style: TextStyle(
                  fontSize: 11,
                  color: AppPalette.of(context).muted,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _exampleRow(
    BuildContext context,
    WordEntry entry,
    int position,
    Map<String, String> index,
    AtlasSource source,
  ) {
    final example = entry.ex[position];
    final t = Translations.of(context);
    final kind = _kindOf(position);
    final url = kind.isEmpty ? null : source.audioUrl(entry.id, kind, entry.m);
    const style = TextStyle(height: 1.5, fontWeight: FontWeight.w500);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _ExampleSentence(
                  text: example.en,
                  style: style,
                  entryId: entry.id,
                  index: index,
                ),
              ),
              const SizedBox(width: 4),
              if (url != null)
                Semantics(
                  button: true,
                  label: t.word.sentence,
                  child: Tooltip(
                    message: t.word.sentence,
                    child: IconButton(
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints.tightFor(
                        width: 32,
                        height: 32,
                      ),
                      color: _playing == position
                          ? AppPalette.of(context).accentText
                          : AppPalette.of(context).muted,
                      icon: Icon(
                        _playing == position
                            ? Icons.graphic_eq
                            : Icons.volume_up,
                      ),
                      onPressed: () => _toggle(position, url),
                    ),
                  ),
                )
              else
                const SizedBox(width: 32),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            example.zh,
            style: TextStyle(height: 1.5, color: AppPalette.of(context).muted),
          ),
        ],
      ),
    );
  }
}

/// 一条例句：按词切分，能在词库里命中的词可点按查词，其余按原文直出。
class _ExampleSentence extends StatelessWidget {
  const _ExampleSentence({
    required this.text,
    required this.style,
    required this.entryId,
    required this.index,
  });

  final String text;
  final TextStyle style;

  /// 当前词卡词条 id，用于给本词加粗标出。
  final String entryId;
  final Map<String, String> index;

  static final RegExp _word = RegExp(r"[A-Za-z][A-Za-z'’\-]*");

  @override
  Widget build(BuildContext context) {
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in _word.allMatches(text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, match.start)));
      }
      final word = match.group(0)!;
      final id = resolveWordId(word, index);
      if (id == null) {
        spans.add(TextSpan(text: word));
      } else {
        final isHead = id == entryId;
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: Semantics(
              button: true,
              label: word,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () => showWordLookup(context, id, word: word),
                  child: Text(
                    word,
                    style: isHead
                        ? style.copyWith(
                            fontWeight: FontWeight.w700,
                            decoration: TextDecoration.underline,
                            decorationColor: AppPalette.of(context).accentText,
                            decorationThickness: 2,
                          )
                        : style,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return Text.rich(TextSpan(children: spans), style: style);
  }
}
