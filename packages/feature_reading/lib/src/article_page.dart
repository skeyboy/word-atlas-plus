import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'reading_controller.dart';
import 'reading_parser.dart';
import 'reading_quiz_view.dart';
import 'reading_recommend.dart';

@RoutePage()
class ArticlePage extends ConsumerStatefulWidget {
  const ArticlePage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends ConsumerState<ArticlePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(widget.id);
    });
  }

  // 用 void 表达式体包装，兼容持久化后返回 Future<void> 的 controller 方法。
  void _load(String id) =>
      ref.read(readingControllerProvider.notifier).loadDetail(id);

  void _setBilingual(bool value) =>
      ref.read(readingControllerProvider.notifier).setBilingual(value);

  void _setSize(int value) =>
      ref.read(readingControllerProvider.notifier).setSize(value);

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(readingControllerProvider);
    final state = async.value ?? const ReadingState();
    final detail = state.detail;
    final progress = ref.watch(progressStreamProvider).value;
    final cards = progress?.cards ?? const <String, CardState>{};
    final reads = progress?.drills ?? const <String, DrillRecord>{};
    final learned = cards.keys.toSet();
    final refs =
        ref.watch(atlasControllerProvider).value?.refs ?? const <WordRef>[];
    final words = <String, String>{
      for (final wordRef in refs) wordRef.id: wordRef.word,
    };
    final order = <String, int>{
      for (final wordRef in refs) wordRef.id: wordRef.order,
    };
    final sizeIndex = state.size < 0
        ? 0
        : (state.size >= readingFontScales.length
              ? readingFontScales.length - 1
              : state.size);
    final fontSize = 16.0 * readingFontScales[sizeIndex];
    final percent = (readingFontScales[sizeIndex] * 100).round();

    return Scaffold(
      appBar: AppBar(title: Text(t.reading.articleBrand), centerTitle: false),
      body: (state.detailError != null || (async.hasError && detail == null))
          ? _error(context, t, state.detailError, async.error)
          : detail == null
          ? const Center(child: CircularProgressIndicator())
          : ContentWidth(
              maxWidth: 820,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
                children: [
                  _header(
                    context,
                    t,
                    detail,
                    state,
                    cards,
                    reads,
                    words,
                    fontSize,
                  ),
                  const SizedBox(height: 14),
                  _toolbar(t, state, sizeIndex, percent),
                  const Divider(height: 28),
                  for (var i = 0; i < detail.paras.length; i++) ...[
                    _paragraph(context, detail.paras[i], cards, fontSize),
                    if (state.bilingual &&
                        i < detail.zh.length &&
                        detail.zh[i].isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: Text(
                          detail.zh[i],
                          style: TextStyle(
                            fontSize: fontSize - 1,
                            height: 1.6,
                            color: AppPalette.of(context).muted,
                          ),
                        ),
                      ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    t.reading.legend,
                    style: TextStyle(
                      fontSize: 12,
                      color: AppPalette.of(context).muted,
                    ),
                  ),
                  // 题头、选项说明与结果区统一由 ReadingQuizView 呈现，避免重复 eyebrow。
                  if (detail.quizzes.isNotEmpty)
                    ReadingQuizView(
                      articleId: widget.id,
                      quizzes: detail.quizzes,
                    ),
                  _nextCard(context, t, state.items, learned, reads, order),
                  const SizedBox(height: 20),
                  Center(
                    child: Semantics(
                      button: true,
                      label: t.reading.backList,
                      child: Tooltip(
                        message: t.reading.backList,
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back),
                          label: Text(t.reading.backList),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _error(
    BuildContext context,
    Translations t,
    String? detailError,
    Object? asyncError,
  ) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            t.reading.detailErrorTitle,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            t.reading.detailErrorBody,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: AppPalette.of(context).muted),
          ),
          if (detailError != null || asyncError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                detailError ?? '$asyncError',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: AppPalette.of(context).muted,
                ),
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => _load(widget.id),
            child: Text(t.reading.retry),
          ),
        ],
      ),
    ),
  );

  Widget _header(
    BuildContext context,
    Translations t,
    ReadingDetail detail,
    ReadingState state,
    Map<String, CardState> cards,
    Map<String, DrillRecord> reads,
    Map<String, String> words,
    double fontSize,
  ) {
    final position = state.items.indexWhere((item) => item.id == widget.id) + 1;
    final learnedCount = detail.ids.where(cards.containsKey).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.reading.articleEyebrow.replaceAll(
            '{n}',
            '${position < 1 ? 1 : position}',
          ),
          style: TextStyle(fontSize: 12, color: AppPalette.of(context).muted),
        ),
        const SizedBox(height: 6),
        Text(
          detail.title,
          style: TextStyle(fontSize: fontSize + 8, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          detail.titleZh,
          style: TextStyle(
            fontSize: fontSize + 2,
            color: AppPalette.of(context).muted,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _chip(detail.topic),
            _chip(_cefrLabel(t, detail.cefr)),
            _chip(
              t.reading.minutes.replaceAll(
                '{n}',
                '${readingMinutes(detail.paras)}',
              ),
            ),
            if (isReadingPracticed(reads, widget.id))
              _chip(t.reading.practiced),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          t.reading.keyWords
              .replaceAll('{a}', '$learnedCount')
              .replaceAll('{m}', '${detail.ids.length}'),
          style: TextStyle(fontSize: 12, color: AppPalette.of(context).muted),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final id in detail.ids)
              _chip(
                words[id] ?? id,
                onTap: () => showWordLookup(context, id, word: words[id] ?? id),
              ),
          ],
        ),
      ],
    );
  }

  Widget _toolbar(
    Translations t,
    ReadingState state,
    int sizeIndex,
    int percent,
  ) => Row(
    children: [
      Text(t.reading.bilingual, style: const TextStyle(fontSize: 13)),
      Switch(
        value: state.bilingual,
        onChanged: (value) => _setBilingual(value),
      ),
      const Spacer(),
      Text(t.reading.fontSize, style: const TextStyle(fontSize: 13)),
      const SizedBox(width: 6),
      Semantics(
        button: true,
        label: t.reading.fontSize,
        child: Tooltip(
          message: t.reading.fontSize,
          child: OutlinedButton(
            onPressed: sizeIndex > 0 ? () => _setSize(sizeIndex - 1) : null,
            child: const Text('字⁻'),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Text(t.reading.fontPercent.replaceAll('{n}', '$percent')),
      const SizedBox(width: 8),
      Semantics(
        button: true,
        label: t.reading.fontSize,
        child: Tooltip(
          message: t.reading.fontSize,
          child: OutlinedButton(
            onPressed: sizeIndex < readingFontScales.length - 1
                ? () => _setSize(sizeIndex + 1)
                : null,
            child: const Text('字⁺'),
          ),
        ),
      ),
    ],
  );

  Widget _paragraph(
    BuildContext context,
    String text,
    Map<String, CardState> cards,
    double fontSize,
  ) {
    // RichText 不继承 DefaultTextStyle；不显式给 color 时底层按白色渲染，
    // 浅色主题下正文会「只剩中文」。统一与正文取同一个 onSurface。
    final cs = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final learnedInk = palette.accentText;
    final spans = <InlineSpan>[];
    for (final token in parseReadingTokens(text)) {
      switch (token) {
        case ReadingTokenText(:final String text):
          spans.add(
            TextSpan(
              text: text,
              style: TextStyle(
                fontSize: fontSize,
                height: 1.65,
                color: cs.onSurface,
              ),
            ),
          );
        case ReadingTokenWord(:final String id, :final String text):
          final learned = cards.containsKey(id);
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Semantics(
                button: true,
                label: text,
                child: GestureDetector(
                  onTap: () => showWordLookup(context, id, word: text),
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: fontSize,
                      height: 1.65,
                      color: learned ? learnedInk : cs.onSurface,
                      fontWeight: learned ? FontWeight.w600 : null,
                      decoration: TextDecoration.underline,
                      decorationStyle: learned
                          ? TextDecorationStyle.solid
                          : TextDecorationStyle.dashed,
                      decorationColor: learned
                          ? palette.accentText
                          : palette.muted,
                    ),
                  ),
                ),
              ),
            ),
          );
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: RichText(text: TextSpan(children: spans)),
    );
  }

  Widget _nextCard(
    BuildContext context,
    Translations t,
    List<ReadingMeta> items,
    Set<String> learned,
    Map<String, DrillRecord> reads,
    Map<String, int> order,
  ) {
    final next = pickNextReading(
      items,
      currentId: widget.id,
      learned: learned,
      reads: reads,
      order: (id) => order[id] ?? -1,
    );
    if (next == null) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: next.title,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t.reading.nextEyebrow,
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                next.title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                next.titleZh,
                style: TextStyle(
                  fontSize: 13,
                  color: AppPalette.of(context).muted,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t.reading.nextWords
                    .replaceAll('{a}', '${learnedWordCount(next, learned)}')
                    .replaceAll('{m}', '${next.ids.length}'),
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => _load(next.id),
                  child: Text(next.title),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chip(String label, {VoidCallback? onTap}) => Semantics(
    button: onTap != null,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppPalette.of(context).accentSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: AppPalette.of(context).onAccentSoft,
          ),
        ),
      ),
    ),
  );

  String _cefrLabel(Translations t, int cefr) {
    final labels = [
      t.reading.cefr0,
      t.reading.cefr1,
      t.reading.cefr2,
      t.reading.cefr3,
      t.reading.cefr4,
      t.reading.cefr5,
    ];
    return cefr >= 0 && cefr < labels.length ? labels[cefr] : 'CEFR $cefr';
  }
}
