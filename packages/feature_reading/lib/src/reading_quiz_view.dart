import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'reading_controller.dart';
import 'reading_quiz_logic.dart';

typedef _QuizOption = ({
  QuizAnswer answer,
  String label,
  String why,
});

/// R7–R8 判断题区块：说明 → 逐题作答（单选锁定）→ 结果与重练。
///
/// 作答状态、轮次与结果都由 [ReadingController] 托管；本组件只负责呈现。
class ReadingQuizView extends ConsumerStatefulWidget {
  const ReadingQuizView({
    super.key,
    required this.articleId,
    required this.quizzes,
  });

  final String articleId;
  final List<ReadingQuiz> quizzes;

  @override
  ConsumerState<ReadingQuizView> createState() => _ReadingQuizViewState();
}

class _ReadingQuizViewState extends ConsumerState<ReadingQuizView> {
  final GlobalKey _resultKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(readingControllerProvider);
    final state = async.value ?? const ReadingState();
    final questions = quizQuestions(widget.quizzes);
    final controller = ref.read(readingControllerProvider.notifier);

    ref.listen<AsyncValue<ReadingState>>(
      readingControllerProvider,
      (previous, next) {
        final before = previous?.value?.result;
        final after = next.value?.result;
        if (before == null &&
            after != null &&
            after.articleId == widget.articleId) {
          _scheduleScrollToResult();
        }
      },
    );

    if (questions.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        Text(
          t.reading.quizEyebrow.replaceAll('{n}', '${questions.length}'),
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 4),
        Text(
          t.reading.quizTitle,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        _instruction(t),
        const SizedBox(height: 16),
        for (var i = 0; i < questions.length; i++) ...[
          _questionCard(t, i, questions[i], state.answers[i], controller),
        ],
        if (_showResult(state, questions))
          _resultCard(t, state.result!, state.round, controller),
        const SizedBox(height: 8),
      ],
    );
  }

  bool _showResult(ReadingState state, List<ReadingQuiz> questions) {
    final result = state.result;
    if (result == null || result.articleId != widget.articleId) return false;
    return quizRoundComplete(questions, state.answers);
  }

  void _scheduleScrollToResult() {
    Future<void>.delayed(const Duration(milliseconds: 420), () {
      if (!mounted) return;
      final context = _resultKey.currentContext;
      if (context == null) return;
      final instant = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: instant ? Duration.zero : const Duration(milliseconds: 320),
        curve: instant ? Curves.linear : Curves.easeOutCubic,
      );
    });
  }

  List<_QuizOption> _options(Translations t) => [
        (answer: QuizAnswer.t, label: t.reading.optT, why: t.reading.optTWhy),
        (answer: QuizAnswer.f, label: t.reading.optF, why: t.reading.optFWhy),
        (answer: QuizAnswer.ng, label: t.reading.optNG, why: t.reading.optNGWhy),
      ];

  Widget _instruction(Translations t) {
    return Semantics(
      container: true,
      label: t.reading.quizInstruction,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.goldSoft.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.reading.quizInstruction,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in _options(t)) _instructionCard(option),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _instructionCard(_QuizOption option) => ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 250),
        child: Semantics(
          container: true,
          label: '${option.label}. ${option.why}',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.goldSoft),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  option.label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  option.why,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _questionCard(
    Translations t,
    int index,
    ReadingQuiz quiz,
    QuizAnswer? picked,
    ReadingController controller,
  ) {
    final right = picked == quiz.answer;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              container: true,
              label: '${index + 1}. ${quiz.statement}',
              child: Text(
                '${index + 1}. ${quiz.statement}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in _options(t))
                  _optionChip(t, index, quiz, option, picked, controller),
              ],
            ),
            if (picked != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (right ? AppColors.success : AppColors.danger)
                      .withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Semantics(
                  container: true,
                  child: Text(
                    quizFeedbackText(
                      picked: picked,
                      quiz: quiz,
                      answerLabel: _answerLabel(t, quiz.answer),
                      rightTemplate: t.reading.answerRight,
                      wrongTemplate: t.reading.answerWrong,
                    ),
                    style: TextStyle(
                      fontSize: 13,
                      color: right ? AppColors.success : AppColors.danger,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _optionChip(
    Translations t,
    int index,
    ReadingQuiz quiz,
    _QuizOption option,
    QuizAnswer? picked,
    ReadingController controller,
  ) {
    final locked = picked != null;
    final isAnswer = option.answer == quiz.answer;
    final isPicked = picked == option.answer;

    String? tag;
    Color? tone;
    if (locked && isAnswer) {
      tag = isPicked ? t.reading.feedbackRight : t.reading.feedbackAnswer;
      tone = AppColors.success;
    } else if (locked && isPicked) {
      tag = t.reading.feedbackYours;
      tone = AppColors.danger;
    }

    return Semantics(
      container: true,
      label: '${option.label}. ${option.why}${tag == null ? '' : '. $tag'}',
      child: ChoiceChip(
        showCheckmark: false,
        label: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              option.label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            if (tag != null)
              Text(
                tag,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: tone,
                ),
              ),
          ],
        ),
        selected: tag != null,
        onSelected: locked ? null : (_) => controller.answer(index, option.answer),
        selectedColor: tone?.withValues(alpha: 0.12),
        labelStyle: TextStyle(color: locked ? (tone ?? AppColors.muted) : null),
        side: BorderSide(
          color: tone ?? (locked ? AppColors.muted : AppColors.goldSoft),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  Widget _resultCard(
    Translations t,
    ReadingResult result,
    int round,
    ReadingController controller,
  ) {
    final tier = readingQuizTier(result.correct, result.total);
    final title = switch (tier) {
      ReadingQuizTier.all => t.reading.resultAll,
      ReadingQuizTier.most => t.reading.resultMost,
      ReadingQuizTier.few => t.reading.resultFew,
    };
    final body = switch (tier) {
      ReadingQuizTier.all => t.reading.resultAllBody,
      ReadingQuizTier.most || ReadingQuizTier.few => t.reading.resultFewBody,
    };
    final score = t.reading.resultScore
        .replaceAll('{a}', '${result.correct}')
        .replaceAll('{m}', '${result.total}');
    return Card(
      key: _resultKey,
      color: AppColors.goldSoft.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.goldSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    t.reading.quizRound.replaceAll('{n}', '$round'),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(body, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Text(
              score,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.gold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t.reading.notCounted,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: controller.retryQuiz,
                icon: const Icon(Icons.replay, size: 16),
                label: Text(t.reading.retryQuiz),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 选项标签已由 i18n 同时给出中英含义（如「TRUE 正确」/「TRUE Correct」）。
  String _answerLabel(Translations t, QuizAnswer answer) => switch (answer) {
        QuizAnswer.t => t.reading.optT,
        QuizAnswer.f => t.reading.optF,
        QuizAnswer.ng => t.reading.optNG,
      };
}
