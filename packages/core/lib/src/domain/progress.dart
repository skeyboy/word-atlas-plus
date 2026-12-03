import 'package:freezed_annotation/freezed_annotation.dart';

import 'books.dart';
import 'reading.dart';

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
    /// practice 语义（错词重练等）：true 表示本会话不计入 FSRS 复习进度——
    /// 不写 `cards`，`DayStat.r/c/n` 不变；仅累计学习时长 `t`。
    /// 默认 false 保证旧落盘数据反序列化时保持普通复习语义。
    @Default(false) bool progressExempt,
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
    @Default(<String, DrillRecord>{}) Map<String, DrillRecord> drills,
    @Default(BooksProgress()) BooksProgress books,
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
    @Default('grid') String view,
    @Default(false) bool expertRating,
    /// 考试日期（ISO yyyy-MM-dd，空串表示未设置）。
    @Default('') String examDate,
    /// 目标分数（雅思 band）。
    @Default(6.5) double targetBand,
    /// 自动计划开关：开启后每日新词由考试计划反推。
    @Default(false) bool planAuto,
    /// 学习路线：sequential 按难度顺序 / topic 按话题成组。
    @Default('sequential') String route,
    /// 学习路线选中的话题索引（`AtlasInfo.topics` 下标字符串，
    /// 与 `WordRef.topic` 同一套索引；`route=topic` 时生效，空串表示不限）。
    @Default('') String routeTopic,
    /// 复习时先回想：先隐藏图片/释义/例句，作答后展开。
    @Default(true) bool recall,
    /// 词卡英文字体：sans / serif / classic。
    @Default('sans') String wordFont,
    /// 插画风格：atlas 新版 / classic 经典。
    @Default('atlas') String illus,
    /// 会话结尾 / 今日页的逐一点亮动画（GAL-05）；关闭后一次性点亮。
    @Default(true) bool starLit,
    /// 星光开场动画最近一次展示日期（yyyy-MM-dd，空串表示从未展示）。
    @Default('') String splashDate,
    /// 短文阅读字号档位：0..4 对应 [0.9, 1, 1.1, 1.22, 1.36]。
    @Default(1) int readingFontIndex,
    /// 短文阅读是否默认展开中英对照。
    @Default(false) bool readingBilingual,
    /// 界面语言：system 跟随系统 / zh 中文 / en English。
    /// 默认 system，旧备份缺该键时按跟随系统处理。
    @Default('system') String locale,
  }) = _AppSettings;

  factory AppSettings.fromJson(Map<String, dynamic> json) => _$AppSettingsFromJson(json);
}
