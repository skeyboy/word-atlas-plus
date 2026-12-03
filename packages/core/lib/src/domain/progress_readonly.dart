/// 进度只读原因。
enum ProgressReadOnlyReason {
  /// 可正常读写。
  none,

  /// 磁盘上的进度由更高 schema 版本写入，当前版本不得覆盖。
  newerVersion,

  /// 磁盘内容结构畸形且无法安全解析。
  malformed,
}

/// 可选能力：存储实现在检测到不可安全覆盖的数据时置位只读。
///
/// 通过 `store is ProgressReadOnlyGuard` 探测，未实现方无感；
/// 不改动 ProgressStore 本体，避免全仓 fake 实现连锁改动。
abstract interface class ProgressReadOnlyGuard {
  /// 当前词库的只读原因；[ProgressReadOnlyReason.none] 表示可正常读写。
  ProgressReadOnlyReason get progressReadOnlyReason;

  /// 用户显式确认「放弃原数据、以当前版本覆盖」后调用；仅清除保护标志，
  /// 真正的落盘由后续 save 触发。
  Future<void> discardReadOnlyProgress();
}
