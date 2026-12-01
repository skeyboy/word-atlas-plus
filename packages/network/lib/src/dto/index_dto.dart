import 'package:freezed_annotation/freezed_annotation.dart';

part 'index_dto.freezed.dart';
part 'index_dto.g.dart';

/// 线上 index.json 的原始 DTO：words 行是紧凑数组。
@freezed
abstract class AtlasIndexDto with _$AtlasIndexDto {
  const factory AtlasIndexDto({
    @Default('') String id,
    @Default('') String name,
    @Default(0) int count,
    @Default(0) int examples,
    @Default(0) int illustrated,
    @Default(0) int voiced,
    @Default(100) int chunk,
    @Default(<List<String>>[]) List<List<String>> topics,
    @Default(<String>[]) List<String> cefr,
    @Default(<List<Object>>[]) List<List<Object>> words,
  }) = _AtlasIndexDto;

  factory AtlasIndexDto.fromJson(Map<String, dynamic> json) => _$AtlasIndexDtoFromJson(json);
}
