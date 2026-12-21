import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:pub_semver/pub_semver.dart';

part 'update.freezed.dart';

/// 应用更新：平台枚举、版本比较、资产选择与校验的纯逻辑。
///
/// 这里刻意不依赖 Flutter / dart:io：宿主负责判断真实平台并传入对应枚举，
/// 下载与安装由平台侧实现，避免把 Android/iOS 的规则混在一起。

/// 更新包所面向的平台。
enum UpdatePlatform {
  windows,
  macosX64,
  macosArm64,
  android,
  ios,
}

/// 一个可下载的更新资产（对应 GitHub Release 的一个 asset）。
@freezed
abstract class UpdateAsset with _$UpdateAsset {
  const factory UpdateAsset({
    required String name,
    required String url,
    int? size,
    String? sha256,
  }) = _UpdateAsset;
}

/// 一份已下载到本机的安装包元数据。
///
/// 由 UpdateArtifactRegistry 持久化：下载成功后登记，安装到对应版本后清理。
/// 目的是让安装包在 app 重启后仍可复用，直到「对应的版本确实装上」才删除。
@freezed
abstract class UpdateArtifact with _$UpdateArtifact {
  const factory UpdateArtifact({
    /// 下载的资产文件名（与 UpdateAsset.name 一致，用于匹配同一次更新）。
    required String assetName,

    /// 该包对应的目标版本（UpdateRelease.version）。
    required String version,

    /// 本地文件路径。
    required String path,

    /// 下载时的 sha256（与资产一致时用于复用前校验）。
    String? sha256,

    /// 登记时间（毫秒 epoch），仅用于排序与排障。
    required int savedAt,
  }) = _UpdateArtifact;
}

/// 一次可安装的更新版本。
@freezed
abstract class UpdateRelease with _$UpdateRelease {
  const factory UpdateRelease({
    /// 纯版本号，允许 `v` 前缀与 `+build` 后缀。
    required String version,

    /// Release 正文（Markdown），直接展示在更新弹框里。
    @Default('') String notes,

    /// Release 页面 URL，供「查看详情」或 iOS 跳 App Store 使用。
    @Default('') String htmlUrl,

    /// 该版本提供的安装包。
    @Default(<UpdateAsset>[]) List<UpdateAsset> assets,

    /// 是否为预发布版本。
    @Default(false) bool prerelease,
  }) = _UpdateRelease;
}

/// 去掉 `v` 前缀并兼容三段式缺失的 semver 解析。
///
/// 版本来自 tag，历史上有 `v1.0.0-rc.7` 与 `1.0.0` 两种写法；
/// 非法输入返回 null，调用方应忽略而不是抛错。
Version? tryParseVersion(String raw) {
  var text = raw.trim();
  if (text.startsWith('v') || text.startsWith('V')) {
    text = text.substring(1);
  }
  // semver 要求三段；历史版本号偶尔写成 1.0，补 0 而不是拒绝更新检测。
  // 必须重建整段版本号：用 replaceFirst 会把主版本里的相同子串也替换掉
  // （例如 1.1 → 1.0.1），因此按段拆分后精确补位。
  final build = text.contains('+') ? text.substring(text.indexOf('+')) : '';
  final withoutBuild = text.substring(0, text.length - build.length);
  final split = withoutBuild.split('-');
  final nums = split.first.split('.');
  if (nums.length == 2) {
    final prerelease = split.length > 1 ? '-${split.sublist(1).join('-')}' : '';
    text = '${nums[0]}.${nums[1]}.0$prerelease$build';
  }
  try {
    return Version.parse(text);
  } on FormatException {
    return null;
  }
}

/// 下载包对应的版本是否已经被安装（即当前版本 ≥ 包版本）。
///
/// 用于「安装成功后才清理安装包」的判定：仅当当前运行版本不低于包版本，
/// 才认为该包已被消费、可以安全删除。任一版本无法解析时返回 false，
/// 宁可保留安装包也不误删。build metadata 不参与比较（同版本不同 build 视为已安装）。
bool isUpdateInstalled(String currentVersion, String packageVersion) {
  final current = tryParseVersion(currentVersion);
  final package = tryParseVersion(packageVersion);
  if (current == null || package == null) return false;
  Version clean(Version v) => Version(
        v.major,
        v.minor,
        v.patch,
        pre: v.preRelease.isEmpty ? null : v.preRelease.join('.'),
      );
  return clean(current) >= clean(package);
}

/// [latest] 是否严格新于 [current]。
///
/// 任一版本无法解析时返回 false（宁可不提示，也不误报更新）。
/// 同版本不同 build metadata 不视为更新（semver 忽略 build 字段）。
bool isNewerVersion(String current, String latest) {
  final a = tryParseVersion(current);
  final b = tryParseVersion(latest);
  if (a == null || b == null) return false;
  // build metadata 不参与版本高低（1.0.0+7 与 1.0.0+8 是同一版本）。
  final cleanA = Version(
    a.major,
    a.minor,
    a.patch,
    pre: a.preRelease.isEmpty ? null : a.preRelease.join('.'),
  );
  final cleanB = Version(
    b.major,
    b.minor,
    b.patch,
    pre: b.preRelease.isEmpty ? null : b.preRelease.join('.'),
  );
  return cleanB > cleanA;
}

/// 按平台挑选更新资产；找不到合适包时返回 null。
///
/// - Windows：优先 `*-setup.exe`，其次任意 `.exe`；
/// - Android：`.apk`；
/// - macOS：`.dmg`，且文件名必须带对应的架构标记；
/// - iOS：返回 null（App Store 之外不得自行安装）。
UpdateAsset? selectUpdateAsset(UpdateRelease release, UpdatePlatform platform) {
  final assets = release.assets;
  switch (platform) {
    case UpdatePlatform.windows:
      final exes = assets
          .where((a) => a.name.toLowerCase().endsWith('.exe'))
          .toList()
        ..sort((a, b) {
          final aSetup = a.name.toLowerCase().contains('setup') ? 0 : 1;
          final bSetup = b.name.toLowerCase().contains('setup') ? 0 : 1;
          return aSetup.compareTo(bSetup);
        });
      return exes.isEmpty ? null : exes.first;
    case UpdatePlatform.android:
      for (final a in assets) {
        if (a.name.toLowerCase().endsWith('.apk')) return a;
      }
      return null;
    case UpdatePlatform.macosX64:
      for (final a in assets) {
        final n = a.name.toLowerCase();
        if (n.endsWith('.dmg') &&
            (n.contains('x64') || n.contains('x86_64')) &&
            !n.contains('arm64')) {
          return a;
        }
      }
      return null;
    case UpdatePlatform.macosArm64:
      for (final a in assets) {
        final n = a.name.toLowerCase();
        if (n.endsWith('.dmg') && n.contains('arm64') && !n.contains('x64')) {
          return a;
        }
      }
      return null;
    case UpdatePlatform.ios:
      return null;
  }
}

/// 解析 `SHA256SUMS.txt` 风格的文本，返回 `文件名 → 小写 sha256`。
///
/// 兼容 `hash  filename` 与 `hash *filename` 两种格式；空行、注释行与
/// 非 64 位十六进制的行会被忽略。
Map<String, String> parseSha256Sums(String content) {
  final result = <String, String>{};
  for (final line in content.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final match = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+)$').firstMatch(trimmed);
    if (match == null) continue;
    result[match.group(2)!.trim()] = match.group(1)!.toLowerCase();
  }
  return result;
}

/// 校验下载内容与期望 sha256 是否一致。
///
/// [expected] 为空/非法、或 [bytes] 为空时返回 false，避免把错误配置当成通过。
bool verifySha256(Uint8List bytes, String? expected) {
  if (bytes.isEmpty) return false;
  if (expected == null) return false;
  final value = expected.trim().toLowerCase();
  if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(value)) return false;
  return sha256.convert(bytes).toString() == value;
}

/// 本地时区的 `yyyy-MM-dd` 键，与星光开场共用同一套「每天一次」语义。
String updateDateKey(DateTime now) {
  final local = now.isUtc ? now.toLocal() : now;
  final y = local.year.toString().padLeft(4, '0');
  final m = local.month.toString().padLeft(2, '0');
  final d = local.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

/// 是否执行每日首次更新检测。
///
/// [lastCheckDate] 为空表示从未检测；[force] 为设置页的手动检测，
/// 不受当天是否已检测影响。
bool shouldCheckForUpdate({
  required String lastCheckDate,
  required DateTime now,
  bool force = false,
}) => force || lastCheckDate != updateDateKey(now);

/// 将 GitHub Release JSON 中的 tag 归一化为版本号字符串。
String? normalizeReleaseVersion(Object? tag) =>
    tag is String && tag.trim().isNotEmpty ? tag.trim() : null;

/// 把 UTF-8 字节解码为文本；解码失败返回空串（更新说明不是关键路径）。
String decodeUtf8OrEmpty(List<int> bytes) {
  try {
    return utf8.decode(bytes);
  } on Object {
    return '';
  }
}
