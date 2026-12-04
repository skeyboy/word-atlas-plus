import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

part 'books_controller.g.dart';

/// 数据源与书房进度门面由宿主 DI 容器提供，Riverpod 只负责消费与缓存。
@riverpod
BooksSource booksSource(Ref ref) => appLocator<BooksSource>();

@riverpod
BooksStore booksStore(Ref ref) => appLocator<BooksStore>();

/// 单章正文（章节内容较大，按书+章号缓存）。
@riverpod
Future<Chapter> bookChapter(Ref ref, String bookId, int chapter) =>
    ref.watch(booksSourceProvider).loadChapter(bookId, chapter);

class BooksState {
  const BooksState({required this.index, required this.progress});

  final BooksIndex index;
  final BooksProgress progress;

  BooksState copyWith({BooksIndex? index, BooksProgress? progress}) =>
      BooksState(
        index: index ?? this.index,
        progress: progress ?? this.progress,
      );
}

@riverpod
class BooksController extends _$BooksController {
  @override
  Future<BooksState> build() async {
    final index = await ref.watch(booksSourceProvider).loadIndex();
    final progress = ref.read(booksStoreProvider).books;
    return BooksState(index: index, progress: progress);
  }

  Future<void> setMode(ReadingMode mode) async {
    final current = state.requireValue;
    final prefs = current.progress.prefs.copyWith(mode: mode);
    await ref.read(booksStoreProvider).setPrefs(prefs);
    state = AsyncData(
      current.copyWith(progress: current.progress.copyWith(prefs: prefs)),
    );
  }

  Future<void> setSize(int size) async {
    final current = state.requireValue;
    final next = size.clamp(0, 4);
    final prefs = current.progress.prefs.copyWith(size: next);
    await ref.read(booksStoreProvider).setPrefs(prefs);
    state = AsyncData(
      current.copyWith(progress: current.progress.copyWith(prefs: prefs)),
    );
  }

  /// 行距档位 0..2（紧凑/适中/宽松）。
  Future<void> setLeading(int leading) async {
    final current = state.requireValue;
    final prefs = current.progress.prefs.copyWith(leading: leading.clamp(0, 2));
    await ref.read(booksStoreProvider).setPrefs(prefs);
    state = AsyncData(
      current.copyWith(progress: current.progress.copyWith(prefs: prefs)),
    );
  }

  /// 朗读速度档位 0..2（0.8×/1×/1.2×）。
  Future<void> setRate(int rate) async {
    final current = state.requireValue;
    final prefs = current.progress.prefs.copyWith(rate: rate.clamp(0, 2));
    await ref.read(booksStoreProvider).setPrefs(prefs);
    state = AsyncData(
      current.copyWith(progress: current.progress.copyWith(prefs: prefs)),
    );
  }

  /// 朗读语言 en/zh。
  Future<void> setLang(String lang) async {
    final current = state.requireValue;
    final prefs = current.progress.prefs.copyWith(
      lang: lang == 'zh' ? 'zh' : 'en',
    );
    await ref.read(booksStoreProvider).setPrefs(prefs);
    state = AsyncData(
      current.copyWith(progress: current.progress.copyWith(prefs: prefs)),
    );
  }

  /// 雅思词高亮开关。
  Future<void> setHighlight(bool value) async {
    final current = state.requireValue;
    final prefs = current.progress.prefs.copyWith(highlight: value);
    await ref.read(booksStoreProvider).setPrefs(prefs);
    state = AsyncData(
      current.copyWith(progress: current.progress.copyWith(prefs: prefs)),
    );
  }

  /// 环境声开关（仅持久化，音效资源后续接入）。
  Future<void> setAmbience(bool value) async {
    final current = state.requireValue;
    final prefs = current.progress.prefs.copyWith(ambience: value);
    await ref.read(booksStoreProvider).setPrefs(prefs);
    state = AsyncData(
      current.copyWith(progress: current.progress.copyWith(prefs: prefs)),
    );
  }

  Future<void> savePosition(String book, int ch, int p, double pct) =>
      ref.read(booksStoreProvider).setPos(book, ch, p, pct);

  /// 记录朗读位置；同时刷新内存态，书架入口无需重启即可出现。
  Future<void> saveAudioPosition(BookAudioPos pos) async {
    await ref.read(booksStoreProvider).setAudio(pos);
    // 页面 dispose 时仍会补写一次；此时 provider 可能已随之销毁。
    if (!ref.mounted) return;
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        progress: current.progress.copyWith(
          audio: <String, BookAudioPos>{
            ...current.progress.audio,
            pos.book: pos,
          },
        ),
      ),
    );
  }

  Future<void> markRead(String book, int ch) =>
      ref.read(booksStoreProvider).markRead('$book:$ch');
}
