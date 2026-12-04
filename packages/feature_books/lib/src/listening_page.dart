import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'audio_progress.dart';
import 'books_controller.dart';
import 'reader_audio.dart';

/// 全屏聆听（BK-15）：深色沉浸背景 + 逐句大字 + karaoke 逐词高亮。
class ListeningPage extends ConsumerStatefulWidget {
  const ListeningPage({
    super.key,
    required this.bookId,
    required this.chapter,
    this.startIndex = 0,
  });

  final String bookId;
  final int chapter;

  /// 从章节页进入时接续的句序号。
  final int startIndex;

  @override
  ConsumerState<ListeningPage> createState() => _ListeningPageState();
}

class _ListeningPageState extends ConsumerState<ListeningPage> {
  late final ReadingEngine _engine = ReadingEngine(
    audioUrlOf: (pid, {zh = false}) => appLocator<BooksSource>().audioUrl(
      widget.bookId,
      widget.chapter,
      pid,
      zh: zh,
    ),
  );

  bool _opened = false;
  bool _interruptNotified = false;
  bool _wasPlaying = false;
  String? _lastAudioKey;
  AppLifecycleListener? _lifecycle;
  late final BooksController _books;

  @override
  void initState() {
    super.initState();
    _books = ref.read(booksControllerProvider.notifier);
    _engine.addListener(_onEngineTick);
    _lifecycle = AppLifecycleListener(
      onPause: _saveAudioPosition,
      onDetach: _saveAudioPosition,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (_opened) return;
    _opened = true;
    final prefs = ref.read(booksControllerProvider).value?.progress.prefs;
    try {
      final chapter = await ref.read(
        bookChapterProvider(widget.bookId, widget.chapter).future,
      );
      _engine.open(chapter, lang: prefs?.lang ?? 'en');
      if (widget.startIndex > 0) {
        await _engine.seekTo(widget.startIndex);
      } else {
        await _engine.play();
      }
    } on Object {
      // 章节加载失败：显示不可用态，用户可退出。
    }
  }

  void _onEngineTick() {
    if (!mounted) return;
    setState(() {});
    _maybeNotifyInterrupt();
    final playing = _engine.status == ReadingStatus.playing;
    if (_wasPlaying && !playing) _saveAudioPosition();
    _wasPlaying = playing;
    final sentence = _engine.current;
    if (sentence == null) return;
    final key = '${sentence.pid}:${sentence.index}';
    if (key == _lastAudioKey) return;
    _lastAudioKey = key;
    _saveAudioPosition();
  }

  void _saveAudioPosition() {
    saveAudioPosition(
      _books,
      _engine,
      bookId: widget.bookId,
      chapter: widget.chapter,
    );
  }

  /// 系统中断 / 拔耳机只提示一次；恢复播放后复位。
  void _maybeNotifyInterrupt() {
    if (!_engine.interrupted) {
      _interruptNotified = false;
      return;
    }
    if (_interruptNotified) return;
    _interruptNotified = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t.books.audioInterrupted),
          duration: const Duration(seconds: 3),
        ),
      );
    });
  }

  @override
  void dispose() {
    _saveAudioPosition();
    _lifecycle?.dispose();
    _engine.removeListener(_onEngineTick);
    _engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final book = ref
        .watch(booksControllerProvider)
        .value
        ?.index
        .books
        .where((b) => b.id == widget.bookId)
        .firstOrNull;

    return Scaffold(
      body: Semantics(
        label: t.books.listenLabel,
        container: true,
        child: Focus(
          autofocus: true,
          onKeyEvent: _onKeyEvent,
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[AppColors.night, Color(0xFF141C36)],
              ),
            ),
            child: SafeArea(
              child: ListenableBuilder(
                listenable: _engine,
                builder: (context, _) => Column(
                  children: [
                    _topBar(book?.titleZh),
                    Expanded(child: _body(reduceMotion)),
                    _controls(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _topBar(String? bookTitle) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close, size: 18, color: Colors.white70),
            label: Text(
              t.books.exitListen,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ),
          const Spacer(),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (bookTitle != null)
                Text(
                  bookTitle,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              Text(
                t.books.chapterN.replaceAll('{n}', '${widget.chapter}'),
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _body(bool reduceMotion) {
    if (_engine.status == ReadingStatus.unavailable) {
      return Center(
        child: Text(
          t.books.audioUnavailable,
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
        ),
      );
    }
    if (_engine.queue.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.gold),
      );
    }
    final sentence = _engine.current!;
    final para = _engine.paragraphOf(sentence.pid);
    final paraQueue = _engine.queue
        .where((s) => s.pid == sentence.pid)
        .toList();
    final translation = sentence.isZh ? null : para?.zh;

    return Center(
      child: ContentWidth(
        maxWidth: 640,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in paraQueue)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: _sentenceView(s, s == sentence, reduceMotion),
                ),
              if (translation != null && translation.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    translation,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.7,
                      color: Colors.white.withValues(alpha: 0.62),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 单句渲染：过去句淡、当前句亮 + karaoke 逐词（依据 wt/zwt）。
  Widget _sentenceView(ReadingSentence s, bool isNow, bool reduceMotion) {
    final para = _engine.paragraphOf(s.pid);
    final pos = _engine.positionSeconds;
    final isPast = _engine.queue.indexOf(s) < _engine.index;

    if (!isNow) {
      return Text(
        s.text,
        style: TextStyle(
          fontSize: 22,
          height: 1.6,
          // 过去句仍要满足大字号 3:1，0.5 在夜空底上约 5.5:1。
          color: Colors.white.withValues(alpha: isPast ? 0.5 : 0.55),
        ),
      );
    }

    final timings = s.isZh ? para?.zwt : para?.wt;
    if (timings == null || timings.isEmpty) {
      return Text(
        s.text,
        style: const TextStyle(
          fontSize: 26,
          height: 1.6,
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    // karaoke：已读词亮金，当前词金色，未读词白。
    final spans = <TextSpan>[];
    var cursor = s.a;
    for (final t in timings) {
      final a = t.a.clamp(s.a, s.b);
      final b = t.b.clamp(a, s.b);
      if (a > cursor) {
        spans.add(_dimSpan(s, cursor, a));
      }
      final spoken = pos >= t.t0;
      final active = pos >= t.t0 && pos < t.t1;
      final text = (para != null ? (s.isZh ? para.zh : para.en) : s.text)
          .substring(a, b);
      spans.add(
        TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 26,
            height: 1.6,
            fontWeight: FontWeight.w600,
            color: active
                ? AppColors.gold
                : spoken
                ? Colors.white.withValues(alpha: 0.92)
                : Colors.white.withValues(alpha: 0.45),
            background: active && !reduceMotion
                ? (Paint()..color = AppColors.gold.withValues(alpha: 0.22))
                : null,
          ),
        ),
      );
      cursor = b;
    }
    if (cursor < s.b) spans.add(_dimSpan(s, cursor, s.b));

    return RichText(
      text: TextSpan(
        style: const TextStyle(
          fontSize: 26,
          height: 1.6,
          fontWeight: FontWeight.w600,
        ),
        children: spans,
      ),
    );
  }

  TextSpan _dimSpan(ReadingSentence s, int a, int b) {
    final para = _engine.paragraphOf(s.pid);
    final text = (para != null ? (s.isZh ? para.zh : para.en) : s.text)
        .substring(a.clamp(0, s.b), b.clamp(0, s.b));
    return TextSpan(
      text: text,
      style: TextStyle(
        fontSize: 26,
        height: 1.6,
        fontWeight: FontWeight.w600,
        color: Colors.white.withValues(alpha: 0.92),
      ),
    );
  }

  Widget _controls() {
    final length = _engine.queue.length;
    final playing = _engine.status == ReadingStatus.playing;
    final finished = _engine.status == ReadingStatus.finished;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (length > 0)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: finished ? 1.0 : (_engine.index + 1) / length,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.15),
                color: AppColors.gold,
              ),
            ),
          const SizedBox(height: 8),
          Semantics(
            label: length == 0
                ? ''
                : '${t.books.sentenceProgress.replaceAll('{i}', '${_engine.index + 1}').replaceAll('{n}', '$length')} · ${_engine.speed}×',
            liveRegion: true,
            excludeSemantics: true,
            child: Text(
              length == 0
                  ? ''
                  : '${_engine.index + 1} / $length · ${_engine.speed}×',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.55),
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              Semantics(
                button: true,
                label: t.books.prev,
                child: IconButton(
                  tooltip: t.books.prev,
                  icon: const Icon(Icons.skip_previous, color: Colors.white),
                  onPressed: _engine.previous,
                ),
              ),
              Semantics(
                button: true,
                label: playing ? t.books.pause : t.books.play,
                child: IconButton(
                  tooltip: playing ? t.books.pause : t.books.play,
                  icon: Icon(
                    playing ? Icons.pause_circle : Icons.play_circle,
                    color: AppColors.gold,
                    size: 44,
                  ),
                  onPressed: _engine.toggle,
                ),
              ),
              Semantics(
                button: true,
                label: t.books.next,
                child: IconButton(
                  tooltip: t.books.next,
                  icon: const Icon(Icons.skip_next, color: Colors.white),
                  onPressed: _engine.next,
                ),
              ),
              TextButton(
                onPressed: _engine.cycleSpeed,
                child: Text(
                  '${_engine.speed}×',
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
              TextButton(
                onPressed: () =>
                    _engine.setLang(_engine.lang == 'en' ? 'zh' : 'en'),
                child: Text(
                  _engine.lang == 'en' ? t.books.langEn : t.books.langZh,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.space) {
      _engine.toggle();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _engine.previous();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _engine.next();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }
}
