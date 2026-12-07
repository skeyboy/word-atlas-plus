import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import '../word_index.dart';
import '../word_lookup_dialog.dart';

/// 第 [index] 条例句对应的录音位：第 1 条 `ex`，第 2 条 `ex2`（雅思），
/// 其余没有录音位。词库只保证这两条录音，超出范围不应出现点了没声音的按钮。
String? exampleAudioKind(int index) => switch (index) {
      0 => 'ex',
      1 => 'ex2',
      _ => null,
    };

/// 例句列表：逐句可点按播放，句中词可点按查词。
///
/// 词卡详情、学习初见卡、今日一词共用这一份实现，避免各页面对 `ex` / `ex2`
/// 的覆盖口径不一致（尤其第二条雅思例句曾经没有播放入口）。
class ExampleSentences extends ConsumerStatefulWidget {
  const ExampleSentences({
    super.key,
    required this.entry,
    this.limit,
    this.showHeading = true,
    this.showHint = true,
    this.style = const TextStyle(height: 1.5, fontWeight: FontWeight.w500),
  });

  final WordEntry entry;

  /// 只展示前 N 条；null 表示全部。
  final int? limit;

  /// 是否显示「例句」小标题与查词提示。
  final bool showHeading;
  final bool showHint;

  final TextStyle style;

  @override
  ConsumerState<ExampleSentences> createState() => _ExampleSentencesState();
}

class _ExampleSentencesState extends ConsumerState<ExampleSentences> {
  final AudioPlayer _player = AudioPlayer();
  int? _playing;

  /// 递增代号：切到另一条例句后，上一条 play() Future 完成不再复位状态。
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
      // play() 在播放结束/停止时才完成，先进入播放态再 unawaited。
      unawaited(_player.play());
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(() => _playing = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final index = ref.watch(wordFormIndexProvider);
    final source = ref.read(atlasSourceProvider);
    final entry = widget.entry;
    final total = widget.limit == null
        ? entry.ex.length
        : widget.limit! < entry.ex.length
            ? widget.limit!
            : entry.ex.length;
    if (total == 0) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.showHeading) SectionHeader(title: t.word.examples),
        for (var i = 0; i < total; i++)
          _exampleRow(context, entry, i, index, source),
        if (widget.showHint && index.isNotEmpty)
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
    );
  }

  Widget _exampleRow(
    BuildContext context,
    WordEntry entry,
    int position,
    Map<String, String> index,
    AtlasSource source,
  ) {
    final t = Translations.of(context);
    final example = entry.ex[position];
    final kind = exampleAudioKind(position);
    final url = kind == null ? null : source.audioUrl(entry.id, kind, entry.m);
    final playing = _playing == position;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Semantics(
                  button: url != null,
                  enabled: url != null,
                  label: '${t.word.sentence} ${position + 1}',
                  child: GestureDetector(
                    onTap: url == null
                        ? null
                        : () => unawaited(_toggle(position, url)),
                    child: ExampleSentenceText(
                      key: ValueKey('example-text-$position'),
                      text: example.en,
                      style: widget.style,
                      entryId: entry.id,
                      index: index,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              if (url != null)
                Tooltip(
                  message: '${t.word.sentence} ${position + 1}',
                  child: IconButton(
                    key: ValueKey('example-play-$position'),
                    iconSize: 18,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                    color: playing
                        ? AppPalette.of(context).accentText
                        : AppPalette.of(context).muted,
                    icon: Icon(
                      playing ? Icons.graphic_eq : Icons.volume_up,
                    ),
                    onPressed: () => unawaited(_toggle(position, url)),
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
class ExampleSentenceText extends StatelessWidget {
  const ExampleSentenceText({
    super.key,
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
