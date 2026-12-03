import 'package:freezed_annotation/freezed_annotation.dart';

part 'classic_index_dto.freezed.dart';
part 'classic_index_dto.g.dart';

/// `atlas/classic/index.json` 的原始 DTO：classic 插画的可用 id 清单。
@freezed
abstract class ClassicIndexDto with _$ClassicIndexDto {
  const factory ClassicIndexDto({
    @Default(1) int v,
    @Default(<String>[]) List<String> ids,
  }) = _ClassicIndexDto;

  factory ClassicIndexDto.fromJson(Map<String, dynamic> json) =>
      _$ClassicIndexDtoFromJson(json);
}
