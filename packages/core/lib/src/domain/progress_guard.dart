import 'progress.dart';

/// 当前支持的进度 schema 主版本。
const int kProgressSchemaVersion = 2;

/// 判定备份/存储根的版本意图，便于 UI 给出「由更新版本写入」提示。
///
/// - 非 Map → [ProgressVersionStatus.malformed]
/// - 缺 `version` → [ProgressVersionStatus.legacyNoVersion]（旧格式，可兼容读取）
/// - `version` 非 int → [ProgressVersionStatus.malformed]
/// - `version == kProgressSchemaVersion` → [ProgressVersionStatus.supported]
/// - `version > kProgressSchemaVersion` → [ProgressVersionStatus.unsupportedNewer]
/// - `version < kProgressSchemaVersion`（如 1 或 0）→
///   [ProgressVersionStatus.malformed]（历史版本无法安全映射）
ProgressVersionStatus progressVersionStatus(Object? raw) {
  if (raw is! Map) return ProgressVersionStatus.malformed;
  if (!raw.containsKey('version')) {
    return ProgressVersionStatus.legacyNoVersion;
  }
  final version = raw['version'];
  if (version is! int) return ProgressVersionStatus.malformed;
  if (version == kProgressSchemaVersion) {
    return ProgressVersionStatus.supported;
  }
  if (version > kProgressSchemaVersion) {
    return ProgressVersionStatus.unsupportedNewer;
  }
  return ProgressVersionStatus.malformed;
}

/// 判断一段 JSON（可为 null/非 Map）是否为当前可安全读取的进度。
///
/// 规则：必须是 Map；`version` 缺失视为旧格式（兼容，返回 true）；
/// `version` 存在但非 int 或 != [kProgressSchemaVersion] → false。
bool isSupportedProgressJson(Object? raw) {
  final status = progressVersionStatus(raw);
  return status == ProgressVersionStatus.supported ||
      status == ProgressVersionStatus.legacyNoVersion;
}

/// 同 [isSupportedProgressJson]，但适用于设置段（settings 无版本字段时只校验结构）。
bool isSupportedSettingsJson(Object? raw) {
  if (raw == null) return true;
  if (raw is! Map) return false;
  try {
    AppSettings.fromJson(Map<String, dynamic>.from(raw));
    return true;
  } catch (_) {
    return false;
  }
}

/// 安全解析：不可用/不支持/解析抛错时返回 null，不抛出。
Progress? tryParseProgress(Object? raw) {
  if (!isSupportedProgressJson(raw)) return null;
  final json = _toStringMap(raw);
  if (json == null) return null;
  return _tryParse(() => Progress.fromJson(json));
}

/// 安全解析设置段，同上。
AppSettings? tryParseAppSettings(Object? raw) {
  if (!isSupportedSettingsJson(raw)) return null;
  final json = _toStringMap(raw);
  if (json == null) return null;
  return _tryParse(() => AppSettings.fromJson(json));
}

Map<String, dynamic>? _toStringMap(Object? raw) {
  if (raw is! Map) return null;
  try {
    return Map<String, dynamic>.from(raw);
  } catch (_) {
    return null;
  }
}

T? _tryParse<T>(T Function() parse) {
  try {
    return parse();
  } catch (_) {
    return null;
  }
}

/// 进度 schema 版本意图分类。
enum ProgressVersionStatus {
  /// 无版本字段的旧格式，可兼容读取。
  legacyNoVersion,

  /// 当前版本，可安全读取。
  supported,

  /// 由更新版本写入，必须拒绝读取以免静默降级后覆盖。
  unsupportedNewer,

  /// 结构畸形或历史版本，无法安全读取。
  malformed,
}
