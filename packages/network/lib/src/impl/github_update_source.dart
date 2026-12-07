import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

/// GitHub Releases 专用 Dio。
///
/// 必须独立于词库服务的 Dio：词库 Dio 的 baseUrl 是 `https://0xlei.tech/words/`，
/// 复用它时 [_fetchReleases] 的相对路径 `/repos/...` 会被拼到词库域名上并返回
/// 404，表现为「一直检测不到新版本」。绝不把 UpdateSource 装配成词库 Dio。
Dio createGitHubApiDio() => Dio(
      BaseOptions(
        baseUrl: 'https://api.github.com/',
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(seconds: 20),
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
          'X-GitHub-Api-Version': '2022-11-28',
        },
      ),
    );

/// GitHub Releases 更新源。
///
/// 使用 `/releases` 而不是 `/releases/latest`：后者会跳过 pre-release，
/// 而这批版本以 rc 形式发布，正式版尚未上线时用户也需要能检测到更新。
/// 是否纳入预发布由调用方按「当前版本是否 pre-release」决定。
@LazySingleton(as: UpdateSource)
class GitHubUpdateSource implements UpdateSource {
  GitHubUpdateSource(this._dio);

  final Dio _dio;

  /// 测试钩子：替换 Release 列表 JSON 获取，避免网络请求。
  Future<List<dynamic>> Function(String path)? fetchOverride;

  /// 测试钩子：替换 SHA256SUMS.txt 文本获取。
  Future<String> Function(String url)? fetchTextOverride;

  static const String defaultOwner = 'skeyboy';
  static const String defaultRepo = 'word-atlas-plus';

  Future<List<dynamic>> _fetchReleases() async {
    final override = fetchOverride;
    if (override != null) {
      return override('/repos/$defaultOwner/$defaultRepo/releases?per_page=10');
    }
    final res = await _dio.get<List<dynamic>>(
      '/repos/$defaultOwner/$defaultRepo/releases?per_page=10',
    );
    return res.data ?? const <dynamic>[];
  }

  Future<String> _fetchText(String url) async {
    final override = fetchTextOverride;
    if (override != null) return override(url);
    final res = await _dio.get<String>(
      url,
      options: Options(responseType: ResponseType.plain),
    );
    return res.data ?? '';
  }

  @override
  Future<UpdateRelease?> fetchLatest({bool includePrerelease = false}) async {
    final raw = await _fetchReleases();
    UpdateRelease? best;
    for (final item in raw) {
      if (item is! Map) continue;
      if (item['draft'] == true) continue;
      final prerelease = item['prerelease'] == true;
      if (prerelease && !includePrerelease) continue;
      final version = normalizeReleaseVersion(item['tag_name']);
      if (version == null) continue;
      if (best != null && !isNewerVersion(best.version, version)) continue;

      final parsed = _parseAssets(item['assets']);
      var assets = parsed.assets;
      final sumsUrl = parsed.sumsUrl;
      if (sumsUrl != null && assets.any((a) => a.sha256 == null)) {
        final sums = parseSha256Sums(await _fetchText(sumsUrl));
        if (sums.isNotEmpty) {
          assets = [
            for (final a in assets)
              a.copyWith(sha256: a.sha256 ?? sums[a.name]),
          ];
        }
      }

      best = UpdateRelease(
        version: version,
        notes: item['body'] is String ? item['body'] as String : '',
        htmlUrl: item['html_url'] is String ? item['html_url'] as String : '',
        assets: assets,
        prerelease: prerelease,
      );
    }
    return best;
  }

  /// 返回（资产列表，SHA256SUMS.txt 下载地址）。
  ({List<UpdateAsset> assets, String? sumsUrl}) _parseAssets(Object? raw) {
    if (raw is! List) {
      return (assets: const <UpdateAsset>[], sumsUrl: null);
    }
    final result = <UpdateAsset>[];
    String? sumsUrl;
    for (final entry in raw) {
      if (entry is! Map) continue;
      final name = entry['name'];
      final url = entry['browser_download_url'];
      if (name is! String || url is! String) continue;
      if (name == 'SHA256SUMS.txt' || name.endsWith('-SHA256SUMS.txt')) {
        sumsUrl ??= url;
        continue;
      }
      final size = entry['size'] is int ? entry['size'] as int : null;
      String? sha;
      final digest = entry['digest'];
      if (digest is String && digest.startsWith('sha256:')) {
        sha = digest.substring(7);
      }
      result.add(UpdateAsset(name: name, url: url, size: size, sha256: sha));
    }
    return (assets: result, sumsUrl: sumsUrl);
  }
}
