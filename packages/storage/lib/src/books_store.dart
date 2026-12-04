import 'package:injectable/injectable.dart';
import 'package:word_atlas_core/core.dart';

/// 书房阅读进度的可变草稿；[BooksStore.update] 结束后统一 copyWith 写回 Progress。
class BooksDraft {
  BooksDraft._(this.prefs, this.pos, this.read, this.marks, this.audio);

  BooksPrefs prefs;
  Map<String, BookPos> pos;
  List<String> read;
  List<BookMark> marks;
  Map<String, BookAudioPos> audio;

  BooksProgress build() => BooksProgress(
    prefs: prefs,
    pos: pos,
    read: read,
    marks: marks,
    audio: audio,
  );
}

/// 书房进度瘦门面（D1）：不新增 SharedPreferences key，统一写入 Progress.books，
/// 所有状态委托 [ProgressStore] 持久化，因此自动纳入备份导出/导入。
@LazySingleton()
class BooksStore {
  BooksStore(this._store);

  final ProgressStore _store;

  /// 在一次事务内修改书房状态，结束后立即写盘。
  Future<void> update(void Function(BooksDraft draft) mutator) async {
    final current = _store.progress;
    final books = current.books;
    final draft = BooksDraft._(
      books.prefs,
      Map<String, BookPos>.of(books.pos),
      List<String>.of(books.read),
      List<BookMark>.of(books.marks),
      Map<String, BookAudioPos>.of(books.audio),
    );
    mutator(draft);
    await _store.saveProgress(current.copyWith(books: draft.build()));
  }

  Future<void> setPrefs(BooksPrefs prefs) =>
      update((draft) => draft.prefs = prefs);

  /// 保存某本书的阅读位置；`pct >= 0.9` 不自动标记已读，由 [markRead] 显式处理。
  Future<void> setPos(String book, int ch, int p, double pct) => update(
    (draft) => draft.pos[book] = BookPos(book: book, ch: ch, p: p, pct: pct),
  );

  /// 保存某本书最近一次朗读位置（句子 + 句内偏移），随 Progress 一起备份。
  Future<void> setAudio(BookAudioPos pos) =>
      update((draft) => draft.audio[pos.book] = pos);

  /// 标记章节已读，`key` 约定为 `book:chapter`。
  Future<void> markRead(String key) => update((draft) {
    if (!draft.read.contains(key)) draft.read.add(key);
  });

  Future<void> addMark(BookMark mark) => update((draft) {
    final exists = draft.marks.any(
      (m) => m.book == mark.book && m.ch == mark.ch && m.pid == mark.pid,
    );
    if (!exists) draft.marks.add(mark);
  });

  /// 阅读练习题记录（只写 `progress.drills`，不写 cards、不触发复习）。
  Future<void> recordDrill(String key, {int correct = 0}) async {
    final current = _store.progress;
    final old = current.drills[key];
    await _store.saveProgress(
      current.copyWith(
        drills: <String, DrillRecord>{
          ...current.drills,
          key: DrillRecord(
            n: (old?.n ?? 0) + 1,
            c: (old?.c ?? 0) + correct,
            last: DateTime.now().millisecondsSinceEpoch,
          ),
        },
      ),
    );
  }

  BooksProgress get books => _store.progress.books;
}
