import 'dart:async';

import 'package:word_atlas_core/core.dart';

import 'books_controller.dart';
import 'reader_audio.dart';

/// 把引擎当前句与句内偏移写入 `Progress.books.audio`。
///
/// 不新增 SharedPreferences key：朗读位置随 Progress 一起导出/导入。
/// 引擎还没开始播放（idle）时不写，避免「打开章节又立刻退出」把已有位置
/// 覆盖成第一句。
///
/// 接收 [BooksController] 而不是 `WidgetRef`：`dispose()` 里不能再碰 ref，
/// 页面在 initState 拿到 notifier 后一直复用。
void saveAudioPosition(
  BooksController controller,
  ReadingEngine engine, {
  required String bookId,
  required int chapter,
}) {
  final sentence = engine.current;
  if (sentence == null || engine.status == ReadingStatus.idle) return;
  final spanMs = ((sentence.t1 - sentence.t0) * 1000).round();
  // 读完最后一句时 position 停在 t1：若把偏移存成 span，恢复后会立刻
  // 再次触发「到句尾」，表现为点了继续却没有声音。finished 时回到句首。
  final offset = engine.status == ReadingStatus.finished
      ? 0
      : engine.resumeOffsetMs ??
            ((engine.positionSeconds - sentence.t0) * 1000).round().clamp(
              0,
              spanMs,
            );
  unawaited(
    controller.saveAudioPosition(
      BookAudioPos(
        book: bookId,
        ch: chapter,
        pid: sentence.pid,
        sentence: sentence.index,
        index: engine.index,
        total: engine.queue.length,
        lang: engine.lang,
        offsetMs: offset,
        at: DateTime.now().millisecondsSinceEpoch,
      ),
    ),
  );
}

/// 从保存位置恢复引擎的句子与句内偏移（不自动播放）。
///
/// 优先按 `pid + 段内句序` 精确匹配；语言切换导致句序不一致时退回到该段
/// 第一句，仍比从章首开始更接近用户离开的位置。
void restoreAudioPosition(
  ReadingEngine engine,
  BookAudioPos pos, {
  required String bookId,
  required int chapter,
}) {
  if (pos.book != bookId || pos.ch != chapter || engine.queue.isEmpty) return;
  final exact = engine.indexOfSentence(pid: pos.pid, sentence: pos.sentence);
  final target = exact ?? engine.indexOfSentence(pid: pos.pid, sentence: 0);
  if (target == null) return;
  engine.restoreAt(target, offsetMs: pos.offsetMs);
}

/// 书架上「继续上次朗读」要展示的最近一条位置（按时间倒序取第一条）。
BookAudioPos? latestAudioPosition(Map<String, BookAudioPos> audio) {
  BookAudioPos? latest;
  for (final pos in audio.values) {
    if (latest == null || pos.at >= latest.at) latest = pos;
  }
  return latest;
}
