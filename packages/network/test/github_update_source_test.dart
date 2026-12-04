import 'package:dio/dio.dart';
import 'package:test/test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_network/network.dart';

Map<String, dynamic> release(
  String tag, {
  bool prerelease = false,
  List<Map<String, dynamic>> assets = const <Map<String, dynamic>>[],
}) =>
    <String, dynamic>{
      'tag_name': tag,
      'prerelease': prerelease,
      'draft': false,
      'body': '## fixed\n- bug',
      'html_url': 'https://github.com/skeyboy/word-atlas-plus/releases/tag/$tag',
      'assets': assets,
    };

Map<String, dynamic> asset(String name, {String? digest}) => <String, dynamic>{
      'name': name,
      'browser_download_url': 'https://example.com/$name',
      'size': 123,
      if (digest != null) 'digest': digest,
    };

void main() {
  test('正式用户不会收到 rc 包，预发布用户能收到', () async {
    final source = GitHubUpdateSource(Dio())
      ..fetchOverride = (_) async => <dynamic>[
            release('v1.0.0'),
            release('v1.0.1-rc.1', prerelease: true),
          ];

    final stable = await source.fetchLatest(includePrerelease: false);
    expect(stable?.version, 'v1.0.0');

    final rc = await source.fetchLatest(includePrerelease: true);
    expect(rc?.version, 'v1.0.1-rc.1');
  });

  test('资产 digest 与 SHA256SUMS.txt 补齐校验值', () async {
    const sums =
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  word-atlas-windows-1.0.0-setup.exe\n';
    final source = GitHubUpdateSource(Dio());
    source.fetchOverride = (_) async => <dynamic>[
          release(
            'v1.0.0',
            assets: <Map<String, dynamic>>[
              asset('word-atlas-windows-1.0.0-setup.exe'),
              asset('word-atlas-macos-1.0.0-arm64.dmg', digest: 'sha256:bbbb'),
              asset('SHA256SUMS.txt'),
            ],
          ),
        ];
    source.fetchTextOverride = (_) async => sums;

    final result = await source.fetchLatest(includePrerelease: false);
    expect(result, isNotNull);
    final exe = result!.assets.firstWhere(
      (a) => a.name.endsWith('.exe'),
    );
    expect(exe.sha256, startsWith('aaaa'));
    final dmg = result.assets.firstWhere((a) => a.name.endsWith('.dmg'));
    expect(dmg.sha256, 'bbbb');
    expect(
      selectUpdateAsset(result, UpdatePlatform.windows),
      exe,
    );
    expect(
      selectUpdateAsset(result, UpdatePlatform.macosArm64),
      dmg,
    );
  });
}
