import 'package:word_atlas_core/core.dart';

import 'reading_recommend.dart';

/// R7–R8 判断题的纯逻辑：结果分档、答案判定、反馈拼装与练习记录。
///
/// 不依赖 Flutter / Riverpod，便于单测；与线上语义保持一致。

/// 结果分档：全对 / 过半 / 不到半数。
enum ReadingQuizTier { all, most, few }

/// 按答对数与总题数分档；空题或零分一律落到最低档。
ReadingQuizTier readingQuizTier(int correct, int total) {
  if (total <= 0 || correct <= 0) return ReadingQuizTier.few;
  if (correct >= total) return ReadingQuizTier.all;
  if (correct * 2 > total) return ReadingQuizTier.most;
  return ReadingQuizTier.few;
}

/// 仅保留有效题，避免无效题干/解析进入 UI 与计分。
List<ReadingQuiz> quizQuestions(Iterable<ReadingQuiz> quizzes) =>
    validQuizzes(quizzes);

/// 全部有效题是否都已作答（没有有效题不算完成）。
bool quizRoundComplete(
  Iterable<ReadingQuiz> quizzes,
  Map<int, QuizAnswer> answers,
) {
  final list = validQuizzes(quizzes);
  if (list.isEmpty) return false;
  for (var i = 0; i < list.length; i++) {
    if (!answers.containsKey(i)) return false;
  }
  return true;
}

/// 已作答题目中的答对题数；未作答的题一律计错。
int quizCorrectCount(
  Iterable<ReadingQuiz> quizzes,
  Map<int, QuizAnswer> answers,
) {
  final list = validQuizzes(quizzes);
  var correct = 0;
  for (var i = 0; i < list.length; i++) {
    if (answers[i] == list[i].answer) correct++;
  }
  return correct;
}

/// 构造本轮结果；未全部作答（或无有效题）时返回 null。
ReadingResult? buildQuizResult({
  required String articleId,
  required Iterable<ReadingQuiz> quizzes,
  required Map<int, QuizAnswer> answers,
  required int at,
}) {
  final list = validQuizzes(quizzes);
  if (!quizRoundComplete(list, answers)) return null;
  final correct = quizCorrectCount(list, answers);
  return ReadingResult(
    articleId: articleId,
    correct: correct,
    total: list.length,
    allCorrect: correct == list.length,
    at: at,
  );
}

/// 练习记录写入 `progress.drills` 的纯函数。
///
/// 只碰 `read:<id>` 键：n+1、c+[correct]、last=[at]；
/// 不返回也不修改 cards、days、mistakes。
Map<String, DrillRecord> applyReadingDrill(
  Map<String, DrillRecord> drills,
  String articleId, {
  required int correct,
  required int at,
}) {
  final key = readingDrillKey(articleId);
  final old = drills[key];
  return <String, DrillRecord>{
    ...drills,
    key: DrillRecord(
      n: (old?.n ?? 0) + 1,
      c: (old?.c ?? 0) + correct,
      last: at,
    ),
  };
}

/// 单题反馈文案。[rightTemplate] / [wrongTemplate] 为 i18n 模板，
/// 占位符 `{why}` / `{answer}` 在此替换。
String quizFeedbackText({
  required QuizAnswer picked,
  required ReadingQuiz quiz,
  required String answerLabel,
  required String rightTemplate,
  required String wrongTemplate,
}) {
  final why = quiz.why.trim();
  if (picked == quiz.answer) {
    return rightTemplate.replaceAll('{why}', why);
  }
  return wrongTemplate
      .replaceAll('{answer}', answerLabel)
      .replaceAll('{why}', why);
}
