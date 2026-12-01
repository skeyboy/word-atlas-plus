import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'reading_controller.g.dart';

/// 短文数据源由宿主 DI 容器提供。
@riverpod
ReadingSource readingSource(Ref ref) => appLocator<ReadingSource>();

class ReadingState {
  const ReadingState({
    this.items = const <ReadingMeta>[],
    this.detail,
    this.detailError,
    this.bilingual = false,
    this.size = 1,
  });

  final List<ReadingMeta> items;
  final ReadingDetail? detail;
  final String? detailError;
  final bool bilingual;
  final int size;

  ReadingState copyWith({
    List<ReadingMeta>? items,
    ReadingDetail? detail,
    bool clearDetail = false,
    String? detailError,
    bool clearDetailError = false,
    bool? bilingual,
    int? size,
  }) =>
      ReadingState(
        items: items ?? this.items,
        detail: clearDetail ? null : (detail ?? this.detail),
        detailError: clearDetailError ? null : (detailError ?? this.detailError),
        bilingual: bilingual ?? this.bilingual,
        size: size ?? this.size,
      );
}

@riverpod
class ReadingController extends _$ReadingController {
  @override
  Future<ReadingState> build() async {
    final items = await ref.watch(readingSourceProvider).loadReadingIndex();
    return ReadingState(items: items);
  }

  Future<void> loadDetail(String id) async {
    _patch(
      (s) => s.copyWith(
        clearDetail: true,
        clearDetailError: true,
      ),
    );
    try {
      final detail = await ref.read(readingSourceProvider).loadReading(id);
      _patch((s) => s.copyWith(detail: detail));
    } catch (e) {
      _patch((s) => s.copyWith(detailError: '$e'));
    }
  }

  void retryIndex() => ref.invalidateSelf();

  void setBilingual(bool value) => _patch((s) => s.copyWith(bilingual: value));

  void setSize(int value) =>
      _patch((s) => s.copyWith(size: value.clamp(0, 4)));

  /// 阅读练习只写 `progress.drills`，不写 cards、不计入 FSRS 复习进度。
  Future<void> recordDrill(String id, {required int correct}) async {
    final store = ref.read(progressStoreProvider);
    final progress = store.progress;
    final key = 'read:$id';
    final old = progress.drills[key];
    await store.saveProgress(
      progress.copyWith(
        drills: <String, DrillRecord>{
          ...progress.drills,
          key: DrillRecord(
            n: (old?.n ?? 0) + 1,
            c: (old?.c ?? 0) + correct,
            last: DateTime.now().millisecondsSinceEpoch,
          ),
        },
      ),
    );
  }

  void _patch(ReadingState Function(ReadingState) updater) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(updater(current));
  }
}
