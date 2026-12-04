import 'package:freezed_annotation/freezed_annotation.dart';

part 'books.freezed.dart';
part 'books.g.dart';

/// 阅读模式：英文 / 双语 / 中文。
enum ReadingMode {
  en,
  bi,
  zh;

  String get value => name;

  static ReadingMode from(String v) => ReadingMode.values.firstWhere(
    (e) => e.name == v,
    orElse: () => ReadingMode.bi,
  );
}

/// 段落类型。
enum ParagraphKind { p, verse, letter, epigraph, quote }

/// Books 阅读偏好。
@freezed
abstract class BooksPrefs with _$BooksPrefs {
  const factory BooksPrefs({
    @Default(ReadingMode.bi) ReadingMode mode,
    @Default(1) int size,
    @Default(1) int leading,
    @Default(1) int rate,
    @Default('en') String lang,
    @Default(false) bool ambience,
    @Default(true) bool dynamicIllustration,
    @Default(true) bool bilingual,

    /// 雅思词高亮。
    @Default(true) bool highlight,
  }) = _BooksPrefs;

  factory BooksPrefs.fromJson(Map<String, dynamic> json) =>
      _$BooksPrefsFromJson(json);
}

/// 书签。
@freezed
abstract class BookMark with _$BookMark {
  const factory BookMark({
    required String book,
    required int ch,
    required String pid,
    required int at,
  }) = _BookMark;

  factory BookMark.fromJson(Map<String, dynamic> json) =>
      _$BookMarkFromJson(json);
}

/// 阅读位置。
@freezed
abstract class BookPos with _$BookPos {
  const factory BookPos({
    required String book,
    required int ch,
    @Default(0) int p,
    @Default(0.0) double pct,
  }) = _BookPos;

  factory BookPos.fromJson(Map<String, dynamic> json) =>
      _$BookPosFromJson(json);
}

/// 某本书最近一次朗读位置（跨进程恢复用）。
///
/// `pid` + `sentence` 是恢复定位的稳定锚点（句子在段落内的下标，不随
/// 朗读语言之外的队列长度变化）；`index` / `total` 只用于书架入口展示
/// 「第 i / n 句」。`offsetMs` 为句内偏移，精度到句即可，旧数据为 0 时
/// 从该句开头续播。
@freezed
abstract class BookAudioPos with _$BookAudioPos {
  const factory BookAudioPos({
    required String book,
    required int ch,
    required String pid,
    required int sentence,
    @Default(0) int index,
    @Default(0) int total,
    @Default('en') String lang,
    @Default(0) int offsetMs,
    @Default(0) int at,
  }) = _BookAudioPos;

  factory BookAudioPos.fromJson(Map<String, dynamic> json) =>
      _$BookAudioPosFromJson(json);
}

/// Books 阅读状态（并入统一 Progress 备份）。
@freezed
abstract class BooksProgress with _$BooksProgress {
  const factory BooksProgress({
    @Default(BooksPrefs()) BooksPrefs prefs,
    @Default(<String, BookPos>{}) Map<String, BookPos> pos,
    @Default(<String>[]) List<String> read,
    @Default(<BookMark>[]) List<BookMark> marks,

    /// 每本书最近一次朗读位置（bookId → 位置）。
    /// 默认空 Map：旧备份 / 旧 SharedPreferences 缺少该键时自动兜底。
    @Default(<String, BookAudioPos>{}) Map<String, BookAudioPos> audio,
  }) = _BooksProgress;

  factory BooksProgress.fromJson(Map<String, dynamic> json) =>
      _$BooksProgressFromJson(json);
}

/// 关键句（中英对照）。
@freezed
abstract class KeyLine with _$KeyLine {
  const factory KeyLine({required String en, required String zh}) = _KeyLine;

  factory KeyLine.fromJson(Map<String, dynamic> json) =>
      _$KeyLineFromJson(json);
}

/// 章节元信息。
@freezed
abstract class ChapterMeta with _$ChapterMeta {
  const factory ChapterMeta({
    required int n,
    required String label,
    required String labelZh,
    String? titleZh,
    required int words,
    required int minutes,
    required bool audio,
    bool? audioZh,
    String? plate,
    @Default(true) bool ready,
  }) = _ChapterMeta;

  factory ChapterMeta.fromJson(Map<String, dynamic> json) =>
      _$ChapterMetaFromJson(json);
}

/// 书籍元信息。
@freezed
abstract class Book with _$Book {
  const factory Book({
    required String id,
    required String title,
    required String titleZh,
    required String author,
    required String authorZh,
    required int year,
    required String accent,
    required String level,
    required int chapterCount,
    required String cover,
    required String coverSmall,
    required List<ChapterMeta> chapters,
    required String firstLine,
    required String firstLineZh,
    required String blurbZh,
    required String tone,
    List<double>? coverStar,
    String? sourceZh,
    String? translationZh,
    String? credit,
    KeyLine? keyLine,
  }) = _Book;

  factory Book.fromJson(Map<String, dynamic> json) => _$BookFromJson(json);
}

/// 句子区间。
@freezed
abstract class SentenceSpan with _$SentenceSpan {
  const factory SentenceSpan({
    required int a,
    required int b,
    double? t0,
    double? t1,
  }) = _SentenceSpan;

  factory SentenceSpan.fromJson(Map<String, dynamic> json) =>
      _$SentenceSpanFromJson(json);
}

/// 单词 token。
@freezed
abstract class WordToken with _$WordToken {
  const factory WordToken({
    required int start,
    required int end,
    required String word,
    required int level,
  }) = _WordToken;

  factory WordToken.fromJson(Map<String, dynamic> json) =>
      _$WordTokenFromJson(json);
}

/// 单词级时间戳。
@freezed
abstract class WordTiming with _$WordTiming {
  const factory WordTiming({
    required int a,
    required int b,
    required double t0,
    required double t1,
  }) = _WordTiming;

  factory WordTiming.fromJson(Map<String, dynamic> json) =>
      _$WordTimingFromJson(json);
}

/// 段落。
@freezed
abstract class Paragraph with _$Paragraph {
  const factory Paragraph({
    required String id,
    required ParagraphKind kind,
    required String en,
    required String zh,
    required List<SentenceSpan> sents,
    required String audio,
    String? audioZh,
    List<SentenceSpan>? zhSents,
    required List<WordToken> words,
    List<WordTiming>? wt,
    List<WordTiming>? zwt,
  }) = _Paragraph;

  factory Paragraph.fromJson(Map<String, dynamic> json) =>
      _$ParagraphFromJson(json);
}

/// 章节正文。
@freezed
abstract class Chapter with _$Chapter {
  const factory Chapter({
    required String book,
    required int n,
    required String label,
    required String labelZh,
    String? title,
    String? titleZh,
    required List<Paragraph> paras,
  }) = _Chapter;

  factory Chapter.fromJson(Map<String, dynamic> json) =>
      _$ChapterFromJson(json);
}

/// 场景插画。
@freezed
abstract class Scene with _$Scene {
  const factory Scene({
    required int n,
    required String pid,
    required String img,
    String? captionZh,
  }) = _Scene;

  factory Scene.fromJson(Map<String, dynamic> json) => _$SceneFromJson(json);
}

/// Books 索引。
@freezed
abstract class BooksIndex with _$BooksIndex {
  const factory BooksIndex({required List<Book> books, @Default(1) int v}) =
      _BooksIndex;

  factory BooksIndex.fromJson(Map<String, dynamic> json) =>
      _$BooksIndexFromJson(json);
}
