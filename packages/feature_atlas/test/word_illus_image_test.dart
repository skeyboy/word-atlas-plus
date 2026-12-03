import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/src/atlas_word_tile.dart';
import 'package:word_atlas_feature_atlas/src/widgets/word_image.dart';
import 'package:word_atlas_feature_atlas/src/widgets/word_illus_image.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_network/network.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

/// 内存版 ProgressStore：可读回 settings，验证持久化写入。
class _FakeProgressStore implements ProgressStore {
  _FakeProgressStore({AppSettings? settings})
    : settings = settings ?? const AppSettings();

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

/// 携带真实 URL 的测试 provider：URL 不同 → provider 不同，用于断言
/// 「换的是另一张图」而非同一 URL 加滤镜。
class _UrlProvider extends ImageProvider<Object> {
  const _UrlProvider(this.url, this._image);

  final String url;
  final ui.Image _image;

  @override
  Future<Object> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<Object>(this);

  @override
  ImageStreamCompleter loadImage(Object key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(
        Future<ImageInfo>.value(ImageInfo(image: _image.clone())),
      );

  @override
  bool operator ==(Object other) => other is _UrlProvider && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

final thumbKey = find.byKey(const ValueKey('word-image-thumb'));
final fullKey = find.byKey(const ValueKey('word-image-full'));

/// 当前缩略图层的真实 URL。
String? _thumbUrlOf(WidgetTester tester) {
  final image = tester.widget<Image>(thumbKey);
  return (image.image as _UrlProvider).url;
}

/// classic 清单可配置的假 API。
class _FakeAtlasApi implements AtlasApi {
  _FakeAtlasApi(this.classicIds);

  final Set<String> classicIds;

  @override
  Future<AtlasIndexDto> fetchIndex() => throw UnimplementedError();

  @override
  Future<List<WordEntry>> fetchEntries(int chunk) =>
      throw UnimplementedError();

  @override
  Future<ClassicIndexDto> fetchClassicIds() async =>
      ClassicIndexDto(ids: classicIds.toList());
}

/// 真实 RemoteAtlasSource 子类：走统一的 illusImageUrlProvider 判定分支。
class _TestRemoteSource extends RemoteAtlasSource {
  _TestRemoteSource(Set<String> classicIds) : super(_FakeAtlasApi(classicIds));
}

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

void main() {
  late ui.Image image;

  // createTestImage 需要真实异步，放在 setUpAll（FakeAsync 之外）执行。
  setUpAll(() async {
    image = await createTestImage(width: 8, height: 8);
  });

  Future<void> _pump(
    WidgetTester tester,
    _FakeProgressStore store, {
    required Set<String> classicIds,
    required double width,
    required double height,
    AtlasSource? source,
  }) async {
    final container = ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(
          source ?? _TestRemoteSource(classicIds),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  height: height,
                  child: WordIllusImage(
                    id: 'library',
                    maxHeight: height,
                    providerFactory: (url, {memCacheWidth}) =>
                        _UrlProvider(url, image),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('默认 atlas：URL 为 atlas 集，点按后切到 classic 的真实图片 URL 并持久化', (
    tester,
  ) async {
    final store = _FakeProgressStore();
    await _pump(tester, store, classicIds: {'library'}, width: 300, height: 200);

    // 默认 atlas：thumb/img 均为原路径，按钮语义指向 classic。
    expect(_thumbUrlOf(tester), 'https://0xlei.tech/words/atlas/thumb/library.webp');
    expect(find.byTooltip(t.me.illusClassic), findsOneWidget);
    expect(store.settings.illus, 'atlas');

    await tester.tap(find.byTooltip(t.me.illusClassic));
    await tester.pumpAndSettle();

    // 持久化：写回 store（读回确认）。
    expect(store.settings.illus, 'classic');
    // 换的是另一张图：thumb 与 full 都是 classic 路径，而非同 URL 加滤镜。
    expect(
      _thumbUrlOf(tester),
      'https://0xlei.tech/words/atlas/classic/thumb/library.webp',
    );
    final full = tester.widget<Image>(
      find.descendant(of: fullKey, matching: find.byType(Image)),
    );
    expect(
      (full.image as _UrlProvider).url,
      'https://0xlei.tech/words/atlas/classic/img/library.webp',
    );
    expect(find.byTooltip(t.me.illusAtlas), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('classic 设置但清单不含该 id：URL 回落 atlas，不能 404', (tester) async {
    final store = _FakeProgressStore(
      settings: const AppSettings(illus: 'classic'),
    );
    await _pump(tester, store, classicIds: {'other'}, width: 300, height: 200);

    expect(
      _thumbUrlOf(tester),
      'https://0xlei.tech/words/atlas/thumb/library.webp',
    );
    expect(find.byTooltip(t.me.illusClassic), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('点按切回 atlas：URL 回到原路径并持久化', (tester) async {
    final store = _FakeProgressStore(
      settings: const AppSettings(illus: 'classic'),
    );
    await _pump(tester, store, classicIds: {'library'}, width: 300, height: 200);

    expect(
      _thumbUrlOf(tester),
      'https://0xlei.tech/words/atlas/classic/thumb/library.webp',
    );

    await tester.tap(find.byTooltip(t.me.illusAtlas));
    await tester.pumpAndSettle();

    expect(store.settings.illus, 'atlas');
    expect(
      _thumbUrlOf(tester),
      'https://0xlei.tech/words/atlas/thumb/library.webp',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('填充模式：容器为正方形（AspectRatio 1），可用高度不足时钳高，cover 填满', (
    tester,
  ) async {
    final store = _FakeProgressStore();
    await _pump(tester, store, classicIds: const {}, width: 300, height: 150);

    // 可用 300×150，钳高后容器 150×150，仍为正方形。
    final aspect = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(aspect.aspectRatio, 1);
    expect(tester.getSize(find.byType(AspectRatio)), const Size(150, 150));
    // 填满容器且不拉伸：fit 为 cover（容器与图片同比例，cover 零裁切）。
    expect(tester.widget<WordImage>(find.byType(WordImage)).fit, BoxFit.cover);
    expect(tester.takeException(), isNull);
  });

  testWidgets('统一跟随设置：illus=classic 时网格缩略图与词卡大图 URL 都变为 classic', (
    tester,
  ) async {
    final image = await createTestImage(width: 8, height: 8);
    final store = _FakeProgressStore(
      settings: const AppSettings(illus: 'classic'),
    );
    final container = ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(
          _TestRemoteSource({'library'}),
        ),
      ],
    );
    addTearDown(container.dispose);

    // 同一个 ProviderScope：词卡大图（WordIllusImage）与网格缩略图
    // （AtlasWordTile）同屏渲染，仅由设置决定风格。
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SizedBox(
                    width: 300,
                    height: 200,
                    child: WordIllusImage(
                      id: 'library',
                      maxHeight: 200,
                      providerFactory: (url, {memCacheWidth}) =>
                          _UrlProvider(url, image),
                    ),
                  ),
                  const SizedBox(
                    height: 110,
                    child: AtlasWordTile(
                      ref: WordRef(
                        id: 'library',
                        word: 'library',
                        zh: '图书馆；藏书',
                        ipa: 'ˈlaɪbrəri',
                        cefr: 2,
                        topic: 0,
                        media: 1,
                        order: 0,
                      ),
                      levelLabel: 'B1',
                      topicLabel: '思考',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 词卡大图：thumb 与 full 都是 classic 路径。
    expect(
      _thumbUrlOf(tester),
      'https://0xlei.tech/words/atlas/classic/thumb/library.webp',
    );
    // 网格缩略图（AtlasWordTile 走 CachedNetworkImage）：同样是 classic。
    final gridThumb = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(
      gridThumb.imageUrl,
      'https://0xlei.tech/words/atlas/classic/thumb/library.webp',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('私有词库（非 RemoteAtlasSource）：透传词条地址，不掺 classic', (tester) async {
    final store = _FakeProgressStore(
      settings: const AppSettings(illus: 'classic'),
    );
    final container = ProviderContainer(
      overrides: [
        progressStoreProvider.overrideWithValue(store),
        atlasSourceProvider.overrideWithValue(_FakeLocalSource()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: TranslationProvider(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 300,
                  height: 200,
                  child: WordIllusImage(
                    id: 'library',
                    maxHeight: 200,
                    providerFactory: (url, {memCacheWidth}) =>
                        _UrlProvider(url, image),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 即使设置是 classic，私有词库也必须用词条自带地址。
    expect(_thumbUrlOf(tester), 'https://local.example/media/library.webp');
    expect(tester.takeException(), isNull);
  });
}
