import 'dart:convert';

import 'package:word_atlas_core/core.dart';

/// 备份原文的 schema 版本意图判定：
/// - 单库备份：看 `progress` 段（[progressVersionStatus]）；
/// - 分组备份：看 `progresses` 下每一份，取「最严重」的一个
///   （优先级 unsupportedNewer > malformed > legacyNoVersion > supported），
///   因为分组导入会把每份都写回存储，只要有一份是更新版本就不能放行；
/// - `progress` / `progresses` 都不存在：结构非法，[ProgressVersionStatus.malformed]。
///
/// JSON 解码失败（非 JSON 文本）同样返回 [ProgressVersionStatus.malformed]。
ProgressVersionStatus backupVersionStatus(String json) {
  final root = _decode(json);
  if (root == null) return ProgressVersionStatus.malformed;
  final progresses = root['progresses'];
  if (progresses != null) {
    if (progresses is! Map || progresses.isEmpty) {
      return ProgressVersionStatus.malformed;
    }
    var worst = ProgressVersionStatus.supported;
    for (final value in progresses.values) {
      worst = _worse(worst, progressVersionStatus(value));
    }
    return worst;
  }
  final progress = root['progress'];
  if (progress == null) return ProgressVersionStatus.malformed;
  return progressVersionStatus(progress);
}

/// 提取备份内的 schema 版本号，供「备份来自更新版本」提示展示：
/// 单库取 `progress.version`，分组取各份中最大的 int 版本号；
/// 无法确定时返回 null（UI 需自行回退为当前版本号展示）。
int? backupSchemaVersion(String json) {
  final root = _decode(json);
  if (root == null) return null;
  final progresses = root['progresses'];
  if (progresses is Map) {
    int? max;
    for (final value in progresses.values) {
      if (value is Map && value['version'] is int) {
        final v = value['version'] as int;
        if (max == null || v > max) max = v;
      }
    }
    return max;
  }
  final progress = root['progress'];
  if (progress is Map && progress['version'] is int) {
    return progress['version'] as int;
  }
  return null;
}

/// 安全解码：非 JSON 文本返回 null，不抛出。
Map? _decode(String json) {
  try {
    final decoded = jsonDecode(json);
    return decoded is Map ? decoded : null;
  } catch (_) {
    return null;
  }
}

/// 版本严重度比较：unsupportedNewer > malformed > legacyNoVersion > supported。
ProgressVersionStatus _worse(
  ProgressVersionStatus a,
  ProgressVersionStatus b,
) {
  int rank(ProgressVersionStatus s) => switch (s) {
        ProgressVersionStatus.unsupportedNewer => 3,
        ProgressVersionStatus.malformed => 2,
        ProgressVersionStatus.legacyNoVersion => 1,
        ProgressVersionStatus.supported => 0,
      };
  return rank(a) >= rank(b) ? a : b;
}
