import 'practice_judge.dart';

/// 线上指标口径（practice-reading.md §1.6）的纯 Dart 实现。

/// 用时不足 1 秒不计 WPM。
const int kPracticeWpmMinElapsedMs = 1000;

/// 打字全对后自动跳下一项的间隔。
const int kPracticeAutoAdvanceDelayMs = 260;

/// 听写 WPM 上限。
const int kPracticeDictationWpmCap = 400;

double _nonNegative(num value) {
  final v = value.toDouble();
  return v.isFinite && v > 0 ? v : 0.0;
}

/// 线上 `de()` 的准确率：下限 0、上限 100%，总量为 0 时记 100%。
double practiceAccuracy({required num correct, required num total}) {
  final t = _nonNegative(total);
  if (t == 0) return 1.0;
  final c = _nonNegative(correct);
  return (c > t ? t : c) / t;
}

/// 线上 `de()` 的 WPM：正确单位 / 5 / 分钟；用时 < 1s 归零。
///
/// [cap] 大于 0 时封顶（听写传 [kPracticeDictationWpmCap]）。
double practiceWpm({
  required num units,
  required int elapsedMs,
  int cap = 0,
}) {
  if (elapsedMs < kPracticeWpmMinElapsedMs) return 0;
  final u = _nonNegative(units);
  final wpm = (u / 5) / (elapsedMs / 60000.0);
  final result = cap > 0 && wpm > cap ? cap.toDouble() : wpm;
  return result.isFinite ? result : 0;
}

/// 打字模式自动跳题判定：`trimEnd()` 归一化后与目标一致。
bool shouldPracticeAutoAdvance(
  String input,
  String target, {
  bool enabled = true,
}) {
  if (!enabled) return false;
  final a = normalizePracticeText(input).trimRight();
  final b = normalizePracticeText(target).trimRight();
  return a.isNotEmpty && a == b;
}

/// 260ms 间隔判定（纯函数，便于单测）。
bool practiceAutoAdvanceReady(int elapsedMs) =>
    elapsedMs >= kPracticeAutoAdvanceDelayMs;

/// 听写准确率：逐句词级 score 的平均；无句子时记 100%。
double dictationAccuracy(Iterable<PracticeJudgement> judgements) {
  final list = judgements.toList();
  if (list.isEmpty) return 1.0;
  return list.fold<double>(0.0, (sum, j) => sum + j.score) / list.length;
}

/// 听写 WPM：正确词数按字符口径折算，封顶 400。
double dictationWpm({
  required int correctWords,
  required int elapsedMs,
}) =>
    practiceWpm(
      units: correctWords,
      elapsedMs: elapsedMs,
      cap: kPracticeDictationWpmCap,
    );
