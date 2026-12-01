import 'package:freezed_annotation/freezed_annotation.dart';

part 'atlas.freezed.dart';
part 'atlas.g.dart';

/// 媒体位标记，与 line 数据保持一致：1 插画 / 2 英音 / 4 美音 / 8 例句朗读 / 16 第二例句。
class MediaFlag {
  static const int img = 1;
  static const int uk = 2;
  static const int us = 4;
  static const int ex = 8;
  static const int ex2 = 16;

  const MediaFlag._();

  static bool has(int flags, int bit) => (flags & bit) != 0;
}

/// 紧凑索引中的一行：[id, word, zh, ipa, cefrIndex, topicIndex, media]。
@freezed
abstract class WordRef with _$WordRef {
  const factory WordRef({
    required String id,
    required String word,
    required String zh,
    required String ipa,
    required int cefr,
    required int topic,
    required int media,
    required int order,
  }) = _WordRef;

  factory WordRef.fromList(List<Object?> row, int order) => WordRef(
        id: row[0] as String,
        word: row[1] as String,
        zh: row[2] as String,
        ipa: row[3] as String,
        cefr: (row[4] as num).toInt(),
        topic: (row[5] as num).toInt(),
        media: (row[6] as num).toInt(),
        order: order,
      );

  factory WordRef.fromJson(Map<String, dynamic> json) => _$WordRefFromJson(json);
}

@freezed
abstract class Sense with _$Sense {
  const factory Sense({
    required String pos,
    required String zh,
    required String en,
  }) = _Sense;

  factory Sense.fromJson(Map<String, dynamic> json) => _$SenseFromJson(json);
}

@freezed
abstract class Example with _$Example {
  const factory Example({
    required String en,
    required String zh,
  }) = _Example;

  factory Example.fromJson(Map<String, dynamic> json) => _$ExampleFromJson(json);
}

/// 媒体绝对地址（私有词库场景）；公开词库按 [MediaFlag] 位标记构造 URL。
@freezed
abstract class MediaUrls with _$MediaUrls {
  const factory MediaUrls({
    String? img,
    String? uk,
    String? us,
    String? ex,
    String? ex2,
  }) = _MediaUrls;

  factory MediaUrls.fromJson(Map<String, dynamic> json) => _$MediaUrlsFromJson(json);
}

/// 完整词条。
@freezed
abstract class WordEntry with _$WordEntry {
  const factory WordEntry({
    required String id,
    required String w,
    required String uk,
    required String us,
    required List<Sense> senses,
    required List<Example> ex,
    @Default(<String>[]) List<String> col,
    @Default(<String>[]) List<String> fam,
    @Default(<String>[]) List<String> syn,
    @Default(<String>[]) List<String> ant,
    @Default('') String tip,
    @Default('B1') String cefr,
    @Default('thinking') String topic,
    @Default('') String note,
    @Default(0) int m,
    MediaUrls? media,
  }) = _WordEntry;

  factory WordEntry.fromJson(Map<String, dynamic> json) => _$WordEntryFromJson(json);
}

/// 词库元信息。
@freezed
abstract class AtlasInfo with _$AtlasInfo {
  const factory AtlasInfo({
    required String id,
    required String name,
    required int count,
    required int examples,
    required int illustrated,
    @Default(0) int voiced,
    @Default(100) int chunk,
    required List<List<String>> topics,
    required List<String> cefr,
  }) = _AtlasInfo;

  factory AtlasInfo.fromJson(Map<String, dynamic> json) => _$AtlasInfoFromJson(json);
}
