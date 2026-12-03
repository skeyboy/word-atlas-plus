import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 私有词库（非 RemoteAtlasSource）：词条自带绝对地址。
class _FakeLocalSource implements AtlasSource {
  @override
  String imageUrl(String id, {bool thumb = false}) =>
      'https://local.example/media/$id.webp';

  @override
  Future<AtlasInfo> loadIndex() => throw UnimplementedError();

  @override
  Future<List<WordRef>> loadWordRefs() => throw UnimplementedError();

  @override
  Future<List<WordEntry>> loadChunk(int chunkIndex) =>
      throw UnimplementedError();

  @override
  String? audioUrl(String id, String kind, int mediaFlags) => null;
}

class _FakeStore implements ProgressStore {
  _FakeStore(this.settings);

  @override
  AppSettings settings;

  @override
  Progress progress = const Progress();

  @override
  Future<void> saveProgress(Progress progress) async {}

  @override
  Future<void> saveSettings(AppSettings value) async => settings = value;

  @override
  Future<void> clear() async {}

  @override
  String exportBackup() => '';

  @override
  String exportAllBackups() => '';

  @override
  bool importBackup(String json) => false;

  @override
  int importedDatasetCount() => 0;
}

void main() {
  group('illusImageUrl 纯函数', () {
    test('classic 命中：img/thumb 均为 classic 路径', () {
      expect(
        illusImageUrl({'library'}, 'library', style: kIllusStyleClassic),
        'https://0xlei.tech/words/atlas/classic/img/library.webp',
      );
      expect(
        illusImageUrl(
          {'library'},
          'library',
          thumb: true,
          style: kIllusStyleClassic,
        ),
        'https://0xlei.tech/words/atlas/classic/thumb/library.webp',
      );
    });

    test('清单不含 id / 未就绪 / 风格为 atlas：一律回落 atlas', () {
      const atlas = 'https://0xlei.tech/words/atlas/img/library.webp';
      expect(illusImageUrl({'other'}, 'library', style: kIllusStyleClassic), atlas);
      expect(illusImageUrl(null, 'library', style: kIllusStyleClassic), atlas);
      expect(illusImageUrl({'library'}, 'library', style: kIllusStyleAtlas), atlas);
      expect(illusImageUrl({'library'}, 'library', style: null), atlas);
    });

    test('thumb=false 默认走 img 目录（向后兼容）', () {
      expect(
        illusImageUrl({'library'}, 'library'),
        'https://0xlei.tech/words/atlas/img/library.webp',
      );
    });
  });

  test('illusImageUrlProvider：私有词库透传 source.imageUrl，即使设置是 classic', () {
    final container = ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(
          _FakeStore(const AppSettings(illus: 'classic')),
        ),
        atlasSourceProvider.overrideWithValue(_FakeLocalSource()),
      ],
    );
    addTearDown(container.dispose);

    final url = container.read(
      illusImageUrlProvider((id: 'library', thumb: true)),
    );
    expect(url, 'https://local.example/media/library.webp');
  });
}
