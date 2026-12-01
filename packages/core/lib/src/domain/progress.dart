import 'package:freezed_annotation/freezed_annotation.dart';

part 'progress.freezed.dart';
part 'progress.g.dart';

/// 口音。
class Accent {
  static const String uk = 'uk';
  static const String us = 'us';
}

/// 题型。
enum QuizKind {
  meaning,
  picture,
  listen,
  spell;

  String get value => name;

  static QuizKind from(String v) => QuizKind.values.firstWhere(
        (e) => e.name == v,
        orElse: () => QuizKind.meaning,
      );
}

/// FSRS 评分等级：Again / Hard / Good / Easy 对应 1/2/3/4。
class Rating {
  static const int again = 1;
  static const int hard = 2;
  static const int good = 3;
  static const int easy = 4;

  const Rating._();
}

/// 序列化 FSRS 卡片；时间以毫秒存储，便于 JSON 备份。
@freezed
abstract class CardState with _$CardState {
  const factory CardState({
    required int due,
    @Default(0.0) double s,
    @Default(0.0) double d,
    @Default(0.0) double el,
    @Default(0.0) double sd,
    @Default(0) int ls,
    @Default(0) int reps,
    @Default(0) int lapses,
    @Default(0) int st,
    int? last,
    required int seen,
  }) = _CardState;

  factory CardState.fromJson(Map<String, dynamic> json) => _$CardStateFromJson(json);
}

@freezed
abstract class DayStat with _$DayStat {
  const factory DayStat({
    @Default(0) int n,
    @Default(0) int r,
    @Default(0) int c,
    @Default(0) int t,
  }) = _DayStat;

  factory DayStat.fromJson(Map<String, dynamic> json) => _$DayStatFromJson(json);
}

@freezed
abstract class TypingRound with _$TypingRound {
  const factory TypingRound({
    required int at,
    required String mode,
    required int items,
    required double wpm,
    required double accuracy,
  }) = _TypingRound;

  factory TypingRound.fromJson(Map<String, dynamic> json) => _$TypingRoundFromJson(json);
}

/// 单题步骤：intro 为初见，quiz 为一种练习题型。
@freezed
abstract class StudyStep with _$StudyStep {
  const factory StudyStep.intro(String id) = StudyIntro;
  const factory StudyStep.quiz({
    required String id,
    required QuizKind kind,
    @Default(false) bool retry,
    @Default(<String>[]) List<String> options,
  }) = StudyQuiz;

  factory StudyStep.fromJson(Map<String, dynamic> json) => _$StudyStepFromJson(json);
}

@freezed
abstract class ActiveSession with _$ActiveSession {
  const factory ActiveSession({
    required String id,
    required int started,
    required List<StudyStep> steps,
    required int index,
    @Default(<String, int>{}) Map<String, int> graded,
    @Default(<String>[]) List<String> newIds,
    @Default(<String>[]) List<String> reviewIds,
    int? finished,
  }) = _ActiveSession;

  factory ActiveSession.fromJson(Map<String, dynamic> json) => _$ActiveSessionFromJson(json);
}

/// 学习进度（本地持久化 + 备份导出）。
@freezed
abstract class Progress with _$Progress {
  const factory Progress({
    @Default(2) int version,
    @Default('word-atlas-open') String datasetId,
    @Default(<String, CardState>{}) Map<String, CardState> cards,
    @Default(<String>[]) List<String> bookmarks,
    @Default(<String, DayStat>{}) Map<String, DayStat> days,
    @Default(<TypingRound>[]) List<TypingRound> typing,
    ActiveSession? session,
    @Default(<String>[]) List<String> mistakes,
  }) = _Progress;

  factory Progress.fromJson(Map<String, dynamic> json) => _$ProgressFromJson(json);
}

/// 用户设置。
@freezed
abstract class AppSettings with _$AppSettings {
  const factory AppSettings({
    @Default(Accent.uk) String accent,
    @Default(true) bool autoplay,
    @Default(10) int dailyNew,
    @Default(0.9) double retention,
    @Default('system') String theme,
    @Default(true) bool sfx,
    @Default(true) bool spell,
    @Default(0) int startLevel,
    @Default(false) bool onboarded,
    @Default('open') String dataset,
    @Default('stars') String ambience,
    @Default(0.45) double ambienceVolume,
    @Default(true) bool splash,
  }) = _AppSettings;

  factory AppSettings.fromJson(Map<String, dynamic> json) => _$AppSettingsFromJson(json);
}
