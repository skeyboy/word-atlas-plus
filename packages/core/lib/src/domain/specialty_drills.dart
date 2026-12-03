import 'reading.dart';

/// 合并一次专项练习作答到 DrillRecord：n = 练习轮次 +1，
/// c = 累计答对题数，last = 本轮时间戳（毫秒）。沿用 `{n,c,last}`，
/// 不新增字段、不改 Progress.version。
DrillRecord mergeDrillRecord(
  DrillRecord? previous, {
  required int correct,
  required int total,
  required int now,
}) {
  final capped = total <= 0 ? 0 : correct.clamp(0, total);
  return DrillRecord(
    n: (previous?.n ?? 0) + 1,
    c: (previous?.c ?? 0) + capped,
    last: now,
  );
}

/// 把一条记录写回 progress.drills 的副本，便于 `progress.copyWith(drills: ...)`。
Map<String, DrillRecord> withDrillRecord(
  Map<String, DrillRecord> drills,
  String key,
  DrillRecord record,
) =>
    <String, DrillRecord>{...drills, key: record};
