import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

/// 同义替换 / 易混词的 drill 读写入口。
///
/// 记录直接落在 [ProgressStore.progress.drills]，键为 `para:<w>` / `conf:<id>`，
/// 值沿用 `DrillRecord{n,c,last}`；因此自动走现有备份 / 只读守卫链路，
/// 不需要改 Progress.version，也不需要新增持久化字段。
@lazySingleton
class SpecialtyDrillStore {
  SpecialtyDrillStore(this._progress);

  final ProgressStore _progress;

  /// 当前词库下所有 drill 记录（只读快照）。
  Map<String, DrillRecord> get records =>
      Map<String, DrillRecord>.unmodifiable(_progress.progress.drills);

  /// 读取一条记录；不存在返回 null。
  DrillRecord? record(String key) => _progress.progress.drills[key];

  /// 合并一次作答并落盘；[now] 为毫秒时间戳，默认取当前时间。
  ///
  /// [correct] 会被限制在 0..[total]；n 累加轮次，c 累加答对题数。
  Future<DrillRecord> recordAnswer(
    String key, {
    required int correct,
    required int total,
    int? now,
  }) async {
    final previous = record(key);
    final next = mergeDrillRecord(
      previous,
      correct: correct,
      total: total,
      now: now ?? DateTime.now().millisecondsSinceEpoch,
    );
    await _progress.saveProgress(
      _progress.progress.copyWith(
        drills: withDrillRecord(_progress.progress.drills, key, next),
      ),
    );
    return next;
  }
}
