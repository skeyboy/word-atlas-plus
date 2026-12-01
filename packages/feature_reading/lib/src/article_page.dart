import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'reading_controller.dart';
import 'reading_parser.dart';

const List<String> _cefrLabels = ['入门', '基础', '进阶', '中高级', '高级', '熟练'];
const List<(QuizAnswer, String, String)> _options = [
  (QuizAnswer.t, 'TRUE', '正确'),
  (QuizAnswer.f, 'FALSE', '错误'),
  (QuizAnswer.ng, 'NOT GIVEN', '未提及'),
];

@RoutePage()
class ArticlePage extends ConsumerStatefulWidget {
  const ArticlePage({super.key, required this.id});

  final String id;

  @override
  ConsumerState<ArticlePage> createState() => _ArticlePageState();
}

class _ArticlePageState extends ConsumerState<ArticlePage> {
  final Map<int, QuizAnswer> _answers = <int, QuizAnswer>{};
  bool _recorded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(readingControllerProvider.notifier).loadDetail(widget.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(readingControllerProvider);
    final state = async.value ?? const ReadingState();
    final detail = state.detail;
    final cards = ref.watch(progressStreamProvider).value?.cards ?? const <String, CardState>{};
    final fontSize = 15.0 + state.size * 1.5;

    return Scaffold(
      appBar: AppBar(
        title: const Text('词光短文'),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: '缩小字号',
            icon: const Icon(Icons.text_decrease),
            onPressed: () => ref.read(readingControllerProvider.notifier).setSize(state.size - 1),
          ),
          IconButton(
            tooltip: '放大字号',
            icon: const Icon(Icons.text_increase),
            onPressed: () => ref.read(readingControllerProvider.notifier).setSize(state.size + 1),
          ),
        ],
      ),
      body: (state.detailError != null || (async.hasError && detail == null))
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('未找到这篇短文'),
                  const SizedBox(height: 8),
                  Text(
                    state.detailError ?? '${async.error}',
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => ref.read(readingControllerProvider.notifier).loadDetail(widget.id),
                    child: const Text('重试'),
                  ),
                ],
              ),
            )
          : detail == null
              ? const Center(child: CircularProgressIndicator())
              : ContentWidth(
                  maxWidth: 820,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 48),
                    children: [
                      Text(
                        '词光短文 · ${_cefrLabel(detail.cefr)}',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        detail.title,
                        style: TextStyle(
                          fontSize: fontSize + 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail.titleZh,
                        style: TextStyle(fontSize: fontSize + 2, color: AppColors.muted),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _chip(detail.topic),
                          _chip(_cefrLabel(detail.cefr)),
                          _chip('约 ${readingMinutes(detail.paras)} 分钟'),
                          if (cards.containsKey(widget.id)) _chip('已学重点词'),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const Text('中英对照', style: TextStyle(fontSize: 13)),
                          Switch(
                            value: state.bilingual,
                            onChanged: ref.read(readingControllerProvider.notifier).setBilingual,
                          ),
                        ],
                      ),
                      const Divider(),
                      for (var i = 0; i < detail.paras.length; i++) ...[
                        _paragraph(detail.paras[i], cards, fontSize),
                        if (state.bilingual && i < detail.zh.length && detail.zh[i].isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 18),
                            child: Text(
                              detail.zh[i],
                              style: TextStyle(
                                fontSize: fontSize - 1,
                                height: 1.6,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(height: 8),
                      const Text(
                        '金色实线 是你学过的词，虚线 是还没学的。点一下看释义。',
                        style: TextStyle(fontSize: 12, color: AppColors.muted),
                      ),
                      const SizedBox(height: 28),
                      if (detail.quizzes.isNotEmpty) ...[
                        const Divider(),
                        Text(
                          '判断题 · ${detail.quizzes.length} 道',
                          style: const TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          '检查理解',
                          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 12),
                        for (var i = 0; i < detail.quizzes.length; i++)
                          _quiz(context, i, detail.quizzes[i]),
                        if (_answers.length == detail.quizzes.length) _result(detail),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _paragraph(String text, Map<String, CardState> cards, double fontSize) {
    final spans = <InlineSpan>[];
    for (final token in parseReadingTokens(text)) {
      switch (token) {
        case ReadingTokenText(:final String text):
          spans.add(TextSpan(text: text, style: TextStyle(fontSize: fontSize, height: 1.65)));
        case ReadingTokenWord(:final String id, :final String text):
          final learned = cards.containsKey(id);
          spans.add(
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: GestureDetector(
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$text · ${learned ? '已学' : '未学'}')),
                ),
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: fontSize,
                    height: 1.65,
                    color: learned ? AppColors.gold : null,
                    fontWeight: learned ? FontWeight.w600 : null,
                    decoration: TextDecoration.underline,
                    decorationStyle: learned
                        ? TextDecorationStyle.solid
                        : TextDecorationStyle.dashed,
                    decorationColor: learned ? AppColors.gold : AppColors.muted,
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

  Widget _quiz(BuildContext context, int index, ReadingQuiz quiz) {
    final picked = _answers[index];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${index + 1}. ${quiz.statement}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final (answer, en, zh) in _options)
                  ChoiceChip(
                    label: Text('$en $zh'),
                    selected: picked == answer,
                    onSelected: picked == null
                        ? (_) => _answer(index, quiz, answer)
                        : null,
                  ),
              ],
            ),
            if (picked != null) ...[
              const SizedBox(height: 10),
              Text(
                picked == quiz.answer
                    ? '答对了。${quiz.why}'
                    : '正确答案：${_answerLabel(quiz.answer)}。${quiz.why}',
                style: TextStyle(
                  fontSize: 13,
                  color: picked == quiz.answer ? AppColors.success : AppColors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _answer(int index, ReadingQuiz quiz, QuizAnswer answer) async {
    setState(() => _answers[index] = answer);
    final detail = ref.read(readingControllerProvider).value?.detail;
    if (detail == null || _answers.length != detail.quizzes.length || _recorded) return;
    _recorded = true;
    final allCorrect = detail.quizzes.asMap().entries.every(
          (entry) => _answers[entry.key] == entry.value.answer,
        );
    await ref.read(readingControllerProvider.notifier).recordDrill(
          widget.id,
          correct: allCorrect ? 1 : 0,
        );
  }

  Widget _result(ReadingDetail detail) {
    final correct = detail.quizzes.asMap().entries.where(
          (entry) => _answers[entry.key] == entry.value.answer,
        ).length;
    return Card(
      color: AppColors.goldSoft.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              correct == detail.quizzes.length ? '本轮全部答对。' : '本轮答对 $correct / ${detail.quizzes.length}。',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            const Text('阅读练习已记录，不计入单词复习进度。'),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.goldSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label, style: const TextStyle(fontSize: 12)),
      );

  String _cefrLabel(int cefr) => cefr >= 0 && cefr < _cefrLabels.length
      ? _cefrLabels[cefr]
      : 'CEFR $cefr';

  String _answerLabel(QuizAnswer answer) => switch (answer) {
        QuizAnswer.t => '正确（TRUE）',
        QuizAnswer.f => '错误（FALSE）',
        QuizAnswer.ng => '未提及（NOT GIVEN）',
      };
}
