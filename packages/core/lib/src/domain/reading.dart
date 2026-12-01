import 'package:freezed_annotation/freezed_annotation.dart';

part 'reading.freezed.dart';
part 'reading.g.dart';

/// 练习题记录：n=次数，c=正确数，last=时间戳（毫秒）。
@freezed
abstract class DrillRecord with _$DrillRecord {
  const factory DrillRecord({
    required int n,
    required int c,
    required int last,
  }) = _DrillRecord;

  factory DrillRecord.fromJson(Map<String, dynamic> json) => _$DrillRecordFromJson(json);
}

/// 判断题答案：T / F / NG。
enum QuizAnswer {
  @JsonValue('T')
  t,
  @JsonValue('F')
  f,
  @JsonValue('NG')
  ng;

  String get value => name.toUpperCase();

  static QuizAnswer from(String v) => QuizAnswer.values.firstWhere(
        (e) => e.value == v,
        orElse: () => QuizAnswer.ng,
      );
}

/// 阅读文章元信息。
@freezed
abstract class ReadingMeta with _$ReadingMeta {
  const factory ReadingMeta({
    required String id,
    required String title,
    required String titleZh,
    required String topic,
    required int cefr,
    required List<String> ids,
  }) = _ReadingMeta;

  factory ReadingMeta.fromJson(Map<String, dynamic> json) => _$ReadingMetaFromJson(json);
}

/// 判断题。
@freezed
abstract class ReadingQuiz with _$ReadingQuiz {
  const factory ReadingQuiz({
    @JsonKey(name: 's') required String statement,
    @JsonKey(name: 'a') required QuizAnswer answer,
    required String why,
  }) = _ReadingQuiz;

  factory ReadingQuiz.fromJson(Map<String, dynamic> json) => _$ReadingQuizFromJson(json);
}

/// 阅读文章详情。
@freezed
abstract class ReadingDetail with _$ReadingDetail {
  const factory ReadingDetail({
    required String id,
    required String title,
    required String titleZh,
    required String topic,
    required int cefr,
    required List<String> ids,
    required List<String> paras,
    required List<String> zh,
    @JsonKey(name: 'q') required List<ReadingQuiz> quizzes,
  }) = _ReadingDetail;

  factory ReadingDetail.fromJson(Map<String, dynamic> json) => _$ReadingDetailFromJson(json);
}

/// 正文 token：普通文本或可点词。
@freezed
abstract class ReadingToken with _$ReadingToken {
  const factory ReadingToken.text(String text) = ReadingTokenText;
  const factory ReadingToken.word({
    required String id,
    required String text,
  }) = ReadingTokenWord;
}

/// 答题结果。
@freezed
abstract class ReadingResult with _$ReadingResult {
  const factory ReadingResult({
    required String articleId,
    required int correct,
    required int total,
    required bool allCorrect,
    required int at,
  }) = _ReadingResult;

  factory ReadingResult.fromJson(Map<String, dynamic> json) => _$ReadingResultFromJson(json);
}
