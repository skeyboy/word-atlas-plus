import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'audio_progress.dart';
import 'books_controller.dart';
import 'offline_controller.dart';
import 'reader_audio.dart';
import 'shelf_navigation.dart';
import 'vocab.dart';

/// 行距档位对应行高。
const List<double> _leadingHeights = <double>[1.5, 1.62, 1.85];

/// 章节页深链：id/chapter 走 path，titleZh 走 query。
/// 宿主 PageInfo.builder 用 orElse 从这些参数回填，不依赖 args。
String _chapterPath(String bookId, int chapter, String? titleZh) => Uri(
  pathSegments: <String>['', 'books', bookId, 'chapter', '$chapter'],
  queryParameters: titleZh == null || titleZh.isEmpty
      ? null
      : <String, String>{'titleZh': titleZh},
).toString();

/// 书籍详情：章节列表。点击章节进入阅读器。
@RoutePage()
class BookChaptersPage extends ConsumerWidget {
  const BookChaptersPage({super.key, required this.bookId, this.book});

  final String bookId;
  final Book? book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(booksControllerProvider);
    final current =
        book ??
        async.value?.index.books.where((b) => b.id == bookId).firstOrNull;
    final chapters = current?.chapters ?? const <ChapterMeta>[];
    final progress = async.value?.progress;
    final pos = progress?.pos[bookId];

    return Scaffold(
      appBar: AppBar(
        title: Text(current?.titleZh ?? t.books.chapters),
        centerTitle: false,
        actions: [if (current != null) _OfflinePackButton(book: current)],
      ),
      body: ContentWidth(
        maxWidth: 900,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          children: [
            if (current != null) ...[
              Text(
                current.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${current.authorZh} · ${current.level} · '
                '${current.chapterCount} ${t.books.chaptersUnit}',
                style: TextStyle(
                  color: AppPalette.of(context).muted,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                current.blurbZh.isEmpty ? current.firstLineZh : current.blurbZh,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
            ],
            if (chapters.isEmpty && async.isLoading)
              const Center(child: CircularProgressIndicator())
            else
              for (final meta in chapters)
                _chapterTile(context, bookId, meta, current, progress, pos),
          ],
        ),
      ),
    );
  }

  Widget _chapterTile(
    BuildContext context,
    String bookId,
    ChapterMeta meta,
    Book? current,
    BooksProgress? progress,
    BookPos? pos,
  ) {
    final palette = AppPalette.of(context);
    final isRead = progress?.read.contains('$bookId:${meta.n}') ?? false;
    final isCurrent = pos != null && pos.ch == meta.n;
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isRead ? palette.accent : palette.accentSoft,
          child: Text(
            '${meta.n}',
            style: TextStyle(
              color: isRead ? palette.onAccent : palette.onAccentSoft,
              fontSize: 13,
            ),
          ),
        ),
        title: Text(
          '${meta.labelZh}${meta.titleZh == null ? '' : ' · ${meta.titleZh}'}',
        ),
        subtitle: Row(
          children: [
            Flexible(
              child: Text(
                '${t.books.words.replaceAll('{n}', '${meta.words}')} · ${t.books.minutes.replaceAll('{n}', '${meta.minutes}')}${meta.audio ? ' · ${t.books.hasAudio}' : ''}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
            ),
            if (isCurrent) ...[
              const SizedBox(width: 8),
              Text(
                t.books.continueReading,
                style: TextStyle(fontSize: 12, color: palette.accentText),
              ),
            ],
          ],
        ),
        trailing: isRead
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  t.books.read,
                  style: TextStyle(fontSize: 11, color: palette.onAccentSoft),
                ),
              )
            : const Icon(Icons.chevron_right),
        onTap: meta.ready
            ? () => _openChapter(context, bookId, meta.n, current?.titleZh)
            : null,
      ),
    );
  }

  static void _openChapter(
    BuildContext context,
    String bookId,
    int chapter,
    String? titleZh,
  ) {
    unawaited(context.router.pushPath(_chapterPath(bookId, chapter, titleZh)));
  }
}

/// 章节阅读器：中英对照 + 雅思词高亮 + 逐句朗读 + 阅读设置 + 章末词表。
@RoutePage()
class ChapterPage extends ConsumerStatefulWidget {
  const ChapterPage({
    super.key,
    required this.bookId,
    required this.chapter,
    this.titleZh,
  });

  final String bookId;
  final int chapter;
  final String? titleZh;

  @override
  ConsumerState<ChapterPage> createState() => _ChapterPageState();
}

class _ChapterPageState extends ConsumerState<ChapterPage>
    with WidgetsBindingObserver {
  late final ReadingEngine _engine = ReadingEngine(
    audioUrlOf: (pid, {zh = false}) => appLocator<BooksSource>().audioUrl(
      widget.bookId,
      widget.chapter,
      pid,
      zh: zh,
    ),
  );

  /// 进度写回通道：在 initState 捕获，dispose 里不能再使用 ref。
  late final BooksController _books;

  final ScrollController _scroll = ScrollController();
  final AudioPlayer _wordPlayer = AudioPlayer();
  final List<GlobalKey> _paraKeys = <GlobalKey>[];
  final Map<String, int> _pidIndex = <String, int>{};

  Timer? _saveTimer;
  Timer? _prefetchTimer;
  DateTime _lastUserScroll = DateTime.fromMillisecondsSinceEpoch(0);
  bool _markedRead = false;
  bool _opened = false;
  bool _refsLoaded = false;
  bool _offline = false;
  bool _interruptNotified = false;
  String? _lastSpeakKey;
  String? _lastAudioKey;
  bool _wasPlaying = false;
  bool _audioRestored = false;
  List<WordToken> _vocab = const <WordToken>[];
  Map<String, WordRef> _wordRefs = const <String, WordRef>{};
  AppLifecycleListener? _lifecycle;

  double get _speed => ReadingEngine.speeds[_rate.clamp(0, 2)];

  int get _rate =>
      ref.read(booksControllerProvider).value?.progress.prefs.rate ?? 1;

  @override
  void initState() {
    super.initState();
    _books = ref.read(booksControllerProvider.notifier);
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    _engine.addListener(_onEngineTick);
    _lifecycle = AppLifecycleListener(
      onPause: () {
        _flushSave();
        _saveAudioPosition();
      },
      onDetach: () {
        _flushSave();
        _saveAudioPosition();
      },
    );
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _prefetchTimer?.cancel();
    _flushSave();
    // 进程被系统回收前不一定收到 onPause；退出页面时补一次朗读位置。
    _saveAudioPosition();
    _lifecycle?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _engine.removeListener(_onEngineTick);
    _engine.dispose();
    _wordPlayer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// 窗口尺寸变化后夹住滚动偏移，避免恢复位置越界。
  @override
  void didChangeMetrics() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (_scroll.offset > max) _scroll.jumpTo(max);
    });
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(bookChapterProvider(widget.bookId, widget.chapter));
    final booksAsync = ref.watch(booksControllerProvider);
    final prefs = booksAsync.value?.progress.prefs ?? const BooksPrefs();
    final controller = ref.read(booksControllerProvider.notifier);

    ref.listen(bookChapterProvider(widget.bookId, widget.chapter), (_, next) {
      final value = next.value;
      if (value == null || _opened) return;
      _opened = true;
      _vocab = buildChapterVocab(value.paras);
      _paraKeys
        ..clear()
        ..addAll(
          List<GlobalKey>.generate(value.paras.length, (_) => GlobalKey()),
        );
      _pidIndex
        ..clear()
        ..addEntries(
          List<MapEntry<String, int>>.generate(
            value.paras.length,
            (i) => MapEntry(value.paras[i].id, i),
          ),
        );
      _engine.open(value, lang: prefs.lang);
      _engine.setSpeed(_speed);
      final servedFromCache = _servedFromCache();
      if (servedFromCache != _offline) {
        setState(() => _offline = servedFromCache);
      }
      _schedulePrefetch();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _restore(booksAsync.value?.progress.pos[widget.bookId]);
        _restoreAudio(
          ref
              .read(booksControllerProvider)
              .value
              ?.progress
              .audio[widget.bookId],
        );
        _loadWordRefs();
      });
    });

    // 偏好变化同步到引擎（速度 / 朗读语言）。
    ref.listen(
      booksControllerProvider.select((s) => s.value?.progress.prefs.rate),
      (_, next) {
        if (next != null)
          _engine.setSpeed(ReadingEngine.speeds[next.clamp(0, 2)]);
      },
    );
    ref.listen(
      booksControllerProvider.select((s) => s.value?.progress.prefs.lang),
      (_, next) {
        if (next != null) _engine.setLang(next);
      },
    );

    // 深链进入时进度可能比章节正文晚到：书库数据就绪后补一次朗读位置恢复。
    ref.listen(booksControllerProvider, (_, next) {
      final pos = next.value?.progress.audio[widget.bookId];
      if (pos != null) _restoreAudio(pos);
    });

    final fontSize = 15.0 + prefs.size * 2.0;
    final lineHeight = _leadingHeights[prefs.leading.clamp(0, 2)];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.titleZh == null
              ? t.books.chapterN.replaceAll('{n}', '${widget.chapter}')
              : '${t.books.chapterN.replaceAll('{n}', '${widget.chapter}')} · ${widget.titleZh}',
        ),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: t.books.listenFull,
            icon: const Icon(Icons.headphones),
            onPressed: _engine.hasAudio ? _openListening : null,
          ),
          IconButton(
            tooltip: t.books.settings,
            icon: const Icon(Icons.tune),
            onPressed: () => _showSettings(context, prefs, controller),
          ),
        ],
      ),
      body: Column(
        children: [
          const Divider(height: 1),
          if (_offline) _offlineBadge(context),
          Expanded(
            child: async.when(
              skipLoadingOnReload: true,
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$e',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(
                        bookChapterProvider(widget.bookId, widget.chapter),
                      ),
                      child: Text(t.books.retry),
                    ),
                  ],
                ),
              ),
              data: (value) => Stack(
                children: [
                  NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n is ScrollUpdateNotification &&
                          n.dragDetails != null) {
                        _lastUserScroll = DateTime.now();
                      }
                      return false;
                    },
                    child: Semantics(
                      label: t.books.readerLabel,
                      container: true,
                      child: ContentWidth(
                        maxWidth: 760,
                        child: ListView(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                          children: [
                            Focus(
                              autofocus: true,
                              onKeyEvent: _onKeyEvent,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Center(
                                    child: Text(
                                      value.labelZh,
                                      style: TextStyle(
                                        fontSize: fontSize + 6,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (value.titleZh != null)
                                    Center(
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          value.titleZh!,
                                          style: TextStyle(
                                            fontSize: fontSize + 2,
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 20),
                                  for (var i = 0; i < value.paras.length; i++)
                                    KeyedSubtree(
                                      key: i < _paraKeys.length
                                          ? _paraKeys[i]
                                          : null,
                                      child: _paragraph(
                                        value.paras[i],
                                        prefs.mode,
                                        prefs.highlight,
                                        fontSize,
                                        lineHeight,
                                      ),
                                    ),
                                  const SizedBox(height: 28),
                                  ..._vocabSection(value),
                                  ..._endNav(booksAsync),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _backToReadingButton(),
                ],
              ),
            ),
          ),
          _playerBar(prefs),
        ],
      ),
    );
  }

  /// 离线徽标：命中本地缓存时提示，不阻断阅读。
  Widget _offlineBadge(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.secondaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_done_outlined,
            size: 14,
            color: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 6),
          Text(
            t.books.offlineReady,
            style: TextStyle(fontSize: 12, color: scheme.onSecondaryContainer),
          ),
        ],
      ),
    );
  }

  // —— 引擎联动 ——

  void _onEngineTick() {
    if (!mounted) return;
    setState(() {});
    _maybeNotifyInterrupt();
    final playing = _engine.status == ReadingStatus.playing;
    // 暂停 / 播放结束：记下句内偏移（Def-01 之后 play() 不阻塞，状态即真）。
    if (_wasPlaying && !playing) _saveAudioPosition();
    _wasPlaying = playing;
    final current = _engine.current;
    if (current != null) {
      final audioKey = '${current.pid}:${current.index}';
      if (audioKey != _lastAudioKey) {
        _lastAudioKey = audioKey;
        // 句边界即可（需求允许），暂停 / 退出时再补句内偏移。
        _saveAudioPosition();
      }
    }
    final sentence = current;
    if (sentence == null || _engine.status != ReadingStatus.playing) return;
    final key = '${sentence.pid}:${sentence.index}';
    if (key == _lastSpeakKey) return;
    _lastSpeakKey = key;
    if (DateTime.now().difference(_lastUserScroll) <
        const Duration(seconds: 4)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _ensureSentenceVisible(),
    );
  }

  void _saveAudioPosition() {
    saveAudioPosition(
      _books,
      _engine,
      bookId: widget.bookId,
      chapter: widget.chapter,
    );
  }

  /// 恢复上次听到的句子；只在位置属于当前书 + 当前章时生效。
  void _restoreAudio(BookAudioPos? pos) {
    if (pos == null || _audioRestored || !_opened || _engine.queue.isEmpty) {
      return;
    }
    _audioRestored = true;
    if (pos.book != widget.bookId || pos.ch != widget.chapter) return;
    restoreAudioPosition(
      _engine,
      pos,
      bookId: widget.bookId,
      chapter: widget.chapter,
    );
    final sentence = _engine.current;
    if (sentence == null) return;
    _lastAudioKey = '${sentence.pid}:${sentence.index}';
    final i = _pidIndex[sentence.pid];
    if (i == null || i >= _paraKeys.length) return;
    final ctx = _paraKeys[i].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx, alignment: 0.1, duration: Duration.zero);
  }

  /// 系统中断只提示一次；用户恢复播放后复位。
  void _maybeNotifyInterrupt() {
    if (!_engine.interrupted) {
      _interruptNotified = false;
      return;
    }
    if (_interruptNotified) return;
    _interruptNotified = true;
    // 聆听页盖在上面时由聆听页提示，避免重复。
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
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

  bool _servedFromCache() {
    final source = appLocator<BooksSource>();
    return source is CachedBooksSource && source.lastLoadServedFromCache;
  }

  /// 延迟预取相邻章（不阻塞阅读，失败静默）。
  void _schedulePrefetch() {
    _prefetchTimer?.cancel();
    final source = appLocator<BooksSource>();
    final book = ref
        .read(booksControllerProvider)
        .value
        ?.index
        .books
        .where((b) => b.id == widget.bookId)
        .firstOrNull;
    final count = book?.chapterCount;
    _prefetchTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      final prev = widget.chapter - 1;
      final next = widget.chapter + 1;
      if (prev >= 1) unawaited(source.prefetch(widget.bookId, prev));
      if (count == null || next <= count) {
        unawaited(source.prefetch(widget.bookId, next));
      }
    });
  }

  void _ensureSentenceVisible() {
    if (!mounted || !_scroll.hasClients) return;
    final sentence = _engine.current;
    if (sentence == null) return;
    final i = _pidIndex[sentence.pid];
    if (i == null || i >= _paraKeys.length) return;
    final ctx = _paraKeys[i].currentContext;
    if (ctx == null) return;
    // 减弱动态效果时不做滚动动画，直接跳到当前句。
    final animate = !MediaQuery.disableAnimationsOf(context);
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.1,
      duration: animate ? const Duration(milliseconds: 300) : Duration.zero,
      curve: Curves.easeOut,
    );
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final m = _scroll.position.maxScrollExtent;
    final pct = m <= 0 ? 0.0 : (_scroll.offset / m).clamp(0.0, 1.0);
    if (pct >= 0.9) _markRead();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 700), _flushSave);
  }

  int _currentParaIndex() {
    var last = 0;
    for (var i = 0; i < _paraKeys.length; i++) {
      final ctx = _paraKeys[i].currentContext;
      if (ctx == null) continue;
      final obj = ctx.findRenderObject();
      final box = obj is RenderBox ? obj : null;
      if (box == null || !box.attached) continue;
      final dy = box.localToGlobal(Offset.zero).dy;
      if (dy >= 80) return i;
      last = i;
    }
    return last;
  }

  void _flushSave() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!mounted || !_scroll.hasClients || _paraKeys.isEmpty) return;
    final m = _scroll.position.maxScrollExtent;
    final pct = m <= 0 ? 0.0 : (_scroll.offset / m).clamp(0.0, 1.0);
    if (pct <= 0) return;
    _books.savePosition(
      widget.bookId,
      widget.chapter,
      _currentParaIndex(),
      pct,
    );
  }

  void _markRead() {
    if (_markedRead) return;
    _markedRead = true;
    _books.markRead(widget.bookId, widget.chapter);
  }

  void _restore(BookPos? pos) {
    if (pos == null || pos.ch != widget.chapter || _paraKeys.isEmpty) return;
    final i = pos.p.clamp(0, _paraKeys.length - 1);
    final ctx = _paraKeys[i].currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(ctx, alignment: 0, duration: Duration.zero);
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!_engine.hasAudio) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    // 输入框聚焦时不拦截快捷键（如搜索/批注）。
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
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

  // —— 正文渲染 ——

  Widget _paragraph(
    Paragraph para,
    ReadingMode mode,
    bool highlight,
    double fontSize,
    double lineHeight,
  ) {
    final sentence = _engine.current;
    final speakingEn =
        sentence != null && sentence.pid == para.id && !sentence.isZh;
    final speakingZh =
        sentence != null && sentence.pid == para.id && sentence.isZh;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mode != ReadingMode.zh)
            _english(para, highlight, fontSize, lineHeight, speakingEn),
          if (mode != ReadingMode.en && para.zh.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _zh(para, fontSize - 1, lineHeight, speakingZh),
            ),
        ],
      ),
    );
  }

  Widget _english(
    Paragraph para,
    bool highlight,
    double fontSize,
    double lineHeight,
    bool speaking,
  ) {
    // RichText 不继承 DefaultTextStyle；不显式给 color 时底层按白色渲染，
    // 浅色主题下正文会「只剩中文」。与中文正文统一取 onSurface。
    final base = TextStyle(
      fontSize: fontSize,
      height: lineHeight,
      color: Theme.of(context).colorScheme.onSurface,
    );
    final spans = <InlineSpan>[];
    var cursor = 0;
    final current = _engine.current;
    final sents = [...para.sents]..sort((a, b) => a.a.compareTo(b.a));
    for (final s in sents) {
      final a = s.a.clamp(cursor, para.en.length);
      final b = s.b.clamp(a, para.en.length);
      if (a > cursor) {
        spans.add(TextSpan(text: para.en.substring(cursor, a), style: base));
      }
      final isSpeaking =
          speaking && current != null && current.index == para.sents.indexOf(s);
      spans.addAll(
        _tokensInRange(para.en, para.words, a, b, highlight, base, isSpeaking),
      );
      cursor = b;
    }
    if (cursor < para.en.length) {
      spans.add(TextSpan(text: para.en.substring(cursor), style: base));
    }
    return RichText(
      text: TextSpan(style: base, children: spans),
    );
  }

  List<InlineSpan> _tokensInRange(
    String text,
    List<WordToken> tokens,
    int a,
    int b,
    bool highlight,
    TextStyle base,
    bool speaking,
  ) {
    final markedStyle = base.copyWith(
      color: AppPalette.of(context).accentText,
      fontWeight: FontWeight.w700,
    );
    final speakingStyle = base.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: AppColors.gold,
      backgroundColor: AppColors.gold.withValues(alpha: 0.16),
    );
    final speakingMarkedStyle = markedStyle.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: AppColors.gold,
      backgroundColor: AppColors.gold.withValues(alpha: 0.16),
    );
    final out = <InlineSpan>[];
    var cursor = a;
    for (final token in tokens) {
      final start = token.start.clamp(a, b);
      final end = token.end.clamp(start, b);
      if (start > cursor) {
        out.add(
          TextSpan(
            text: text.substring(cursor, start),
            style: speaking ? speakingStyle : base,
          ),
        );
      }
      final marked = highlight && token.level >= 2;
      final style = speaking
          ? (marked ? speakingMarkedStyle : speakingStyle)
          : (marked ? markedStyle : base);
      out.add(TextSpan(text: text.substring(start, end), style: style));
      cursor = end;
    }
    if (cursor < b) {
      out.add(
        TextSpan(
          text: text.substring(cursor, b),
          style: speaking ? speakingStyle : base,
        ),
      );
    }
    return out;
  }

  Widget _zh(
    Paragraph para,
    double fontSize,
    double lineHeight,
    bool speaking,
  ) {
    final base = TextStyle(
      fontSize: fontSize,
      height: lineHeight,
      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.78),
    );
    if (!speaking || para.zhSents == null || para.zhSents!.isEmpty) {
      return Text(para.zh, style: base);
    }
    final speakingStyle = base.copyWith(
      decoration: TextDecoration.underline,
      decorationColor: AppColors.gold,
      backgroundColor: AppColors.gold.withValues(alpha: 0.16),
    );
    final current = _engine.current;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final s in para.zhSents!) {
      final a = s.a.clamp(cursor, para.zh.length);
      final b = s.b.clamp(a, para.zh.length);
      if (a > cursor)
        spans.add(TextSpan(text: para.zh.substring(cursor, a), style: base));
      final isSpeaking =
          current != null && current.index == para.zhSents!.indexOf(s);
      spans.add(
        TextSpan(
          text: para.zh.substring(a, b),
          style: isSpeaking ? speakingStyle : base,
        ),
      );
      cursor = b;
    }
    if (cursor < para.zh.length) {
      spans.add(TextSpan(text: para.zh.substring(cursor), style: base));
    }
    return RichText(
      text: TextSpan(style: base, children: spans),
    );
  }

  // —— 底部播放器 ——

  Widget _playerBar(BooksPrefs prefs) {
    return ListenableBuilder(
      listenable: _engine,
      builder: (context, _) {
        if (!_engine.hasAudio) return const SizedBox.shrink();
        final unavailable = _engine.status == ReadingStatus.unavailable;
        final playing = _engine.status == ReadingStatus.playing;
        final controller = ref.read(booksControllerProvider.notifier);
        return Semantics(
          container: true,
          label: t.books.playerLabel,
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              border: Border(
                top: BorderSide(color: Theme.of(context).dividerColor),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: unavailable
                    ? Row(
                        children: [
                          Expanded(
                            child: Text(
                              t.books.audioUnavailable,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppPalette.of(context).muted,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _engine.play,
                            child: Text(t.books.retry),
                          ),
                        ],
                      )
                    : Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 2,
                        runSpacing: 0,
                        children: [
                          Semantics(
                            button: true,
                            label: t.books.prev,
                            child: IconButton(
                              tooltip: t.books.prev,
                              icon: const Icon(Icons.skip_previous),
                              onPressed: _engine.previous,
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: playing ? t.books.pause : t.books.play,
                            child: IconButton(
                              tooltip: playing ? t.books.pause : t.books.play,
                              icon: Icon(
                                _engine.status == ReadingStatus.loading
                                    ? Icons.hourglass_top
                                    : playing
                                    ? Icons.pause_circle
                                    : Icons.play_circle,
                              ),
                              color: AppPalette.of(context).accentText,
                              onPressed: _engine.toggle,
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: t.books.next,
                            child: IconButton(
                              tooltip: t.books.next,
                              icon: const Icon(Icons.skip_next),
                              onPressed: _engine.next,
                            ),
                          ),
                          Semantics(
                            label: t.books.sentenceProgress
                                .replaceAll('{i}', '${_engine.index + 1}')
                                .replaceAll('{n}', '${_engine.queue.length}'),
                            liveRegion: true,
                            excludeSemantics: true,
                            child: Text(
                              '${_engine.index + 1} / ${_engine.queue.length}',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppPalette.of(context).muted,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _engine.cycleSpeed,
                            child: Text('${_engine.speed}×'),
                          ),
                          TextButton(
                            onPressed: () => controller.setLang(
                              _engine.lang == 'en' ? 'zh' : 'en',
                            ),
                            child: Text(
                              _engine.lang == 'en'
                                  ? t.books.langEn
                                  : t.books.langZh,
                            ),
                          ),
                          IconButton(
                            tooltip: t.books.listenFull,
                            icon: const Icon(Icons.headphones_outlined),
                            onPressed: _openListening,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _openListening() {
    final index = _engine.hasAudio ? _engine.index : 0;
    _engine.pause();
    // 全屏聆听是根栈上的独立页面：push 后侧栏/底栏收起，pop 回到原tab。
    unawaited(
      context.router.pushPath(
        Uri(
          pathSegments: <String>[
            '',
            'listen',
            widget.bookId,
            '${widget.chapter}',
          ],
          queryParameters: <String, String>{'startIndex': '$index'},
        ).toString(),
      ),
    );
  }

  /// 播放中用户手动滚动后出现；点击回到当前句。
  Widget _backToReadingButton() {
    return ListenableBuilder(
      listenable: _engine,
      builder: (context, _) {
        final sentence = _engine.current;
        if (sentence == null) return const SizedBox.shrink();
        final active =
            _engine.status == ReadingStatus.paused ||
            (_engine.status == ReadingStatus.playing &&
                DateTime.now().difference(_lastUserScroll) <
                    const Duration(seconds: 4));
        if (!active) return const SizedBox.shrink();
        return Positioned(
          right: 16,
          bottom: 12,
          child: FilledButton.tonalIcon(
            onPressed: () {
              _lastUserScroll = DateTime.fromMillisecondsSinceEpoch(0);
              _ensureSentenceVisible();
            },
            icon: const Icon(Icons.center_focus_strong, size: 16),
            label: Text(
              t.books.backToReading,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        );
      },
    );
  }

  // —— 阅读设置（BK-12 / BK-19：移动端底部抽屉，桌面端居中对话框） ——

  void _showSettings(
    BuildContext context,
    BooksPrefs prefs,
    BooksController controller,
  ) {
    final platform = Theme.of(context).platform;
    final width = MediaQuery.sizeOf(context).width;
    final isMobile =
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.android ||
        width < 700;
    final panel = _ReadingSettingsPanel(
      bookId: widget.bookId,
      chapter: widget.chapter,
      fallback: prefs,
      controller: controller,
    );

    if (isMobile) {
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (sheetContext) => ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: panel,
          ),
        ),
      );
      return;
    }

    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420, maxHeight: 640),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: panel,
          ),
        ),
      ),
    );
  }

  // —— 章末雅思词表（BK-17） ——

  Future<void> _loadWordRefs() async {
    if (_vocab.isEmpty || _refsLoaded || !mounted) return;
    _refsLoaded = true;
    try {
      final refs = await ref.read(atlasSourceProvider).loadWordRefs();
      if (!mounted) return;
      setState(() {
        _wordRefs = <String, WordRef>{
          for (final r in refs) r.word.toLowerCase(): r,
        };
      });
    } on Object {
      // 词库加载失败：只显示单词与难度，不阻塞阅读。
    }
  }

  Future<void> _speakWord(WordRef wordRef) async {
    final source = ref.read(atlasSourceProvider);
    final accent = ref.read(progressStoreProvider).settings.accent;
    final url = source.audioUrl(wordRef.id, accent, wordRef.media);
    if (url == null) return;
    try {
      await _wordPlayer.setUrl(url);
      await _wordPlayer.play();
    } on Object {
      // 发音失败静默处理。
    }
  }

  List<Widget> _vocabSection(Chapter value) {
    final theme = Theme.of(context);
    return [
      const Divider(),
      Text(
        t.books.vocab,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        t.books.vocabHint,
        style: TextStyle(fontSize: 12, color: AppPalette.of(context).muted),
      ),
      const SizedBox(height: 12),
      if (_vocab.isEmpty)
        Text(
          t.books.noVocab,
          style: TextStyle(fontSize: 13, color: AppPalette.of(context).muted),
        )
      else
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final token in _vocab) _vocabChip(token, theme)],
        ),
      const SizedBox(height: 24),
    ];
  }

  Widget _vocabChip(WordToken token, ThemeData theme) {
    final ref_ = _wordRefs[token.word.toLowerCase()];
    final canSpeak = ref_ != null;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: canSpeak ? () => _speakWord(ref_) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: theme.cardColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              token.word,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(width: 6),
            Text(
              vocabLevelLabel(token.level),
              style: TextStyle(
                fontSize: 10,
                color: token.level >= 3
                    ? AppPalette.of(context).accentText
                    : AppPalette.of(context).muted,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (ref_ != null) ...[
              const SizedBox(width: 6),
              Text(
                ref_.zh,
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.volume_up,
                size: 13,
                color: AppPalette.of(context).muted,
              ),
            ],
          ],
        ),
      ),
    );
  }

  // —— 章末导航 ——

  List<Widget> _endNav(AsyncValue<BooksState> booksAsync) {
    final book = booksAsync.value?.index.books
        .where((b) => b.id == widget.bookId)
        .firstOrNull;
    final hasNext = book != null && widget.chapter < book.chapterCount;
    return [
      if (hasNext)
        Center(
          child: FilledButton.icon(
            // 下一章用 replacePath 替代 pushReplacement：根栈上的 ChapterPage
            // 被就地替换，返回一次直接回到章节列表，而不是逐章回退。
            onPressed: () => unawaited(
              context.router.replacePath(
                _chapterPath(
                  widget.bookId,
                  widget.chapter + 1,
                  book.chapters
                      .where((m) => m.n == widget.chapter + 1)
                      .firstOrNull
                      ?.titleZh,
                ),
              ),
            ),
            icon: const Icon(Icons.arrow_forward),
            label: Text(t.books.nextChapter),
          ),
        )
      else ...[
        Center(
          child: Text(
            t.books.finishedBook,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: OutlinedButton(
            // 书架是 shell 的「书房」tab，不是根栈底：popUntilRoot 只弹掉
            // 书详情/章节页，随后切回书房 tab 并请求子 tab 切到「原版书」。
            onPressed: () => returnToBooksShelf(context),
            child: Text(t.books.backToShelf),
          ),
        ),
      ],
      const SizedBox(height: 8),
    ];
  }
}

/// 阅读设置面板：移动端抽屉与桌面对话框共用同一份内容。
class _ReadingSettingsPanel extends ConsumerStatefulWidget {
  const _ReadingSettingsPanel({
    required this.bookId,
    required this.chapter,
    required this.fallback,
    required this.controller,
  });

  final String bookId;
  final int chapter;
  final BooksPrefs fallback;
  final BooksController controller;

  @override
  ConsumerState<_ReadingSettingsPanel> createState() =>
      _ReadingSettingsPanelState();
}

class _ReadingSettingsPanelState extends ConsumerState<_ReadingSettingsPanel> {
  int? _cached;
  bool _clearing = false;
  List<String> _packaged = const <String>[];
  bool _cleaningPacks = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCacheCount());
    unawaited(_refreshPackaged());
  }

  Future<void> _refreshCacheCount() async {
    try {
      final info = await appLocator<BooksSource>().cacheInfo();
      if (!mounted) return;
      setState(() => _cached = info.chapters);
    } on Object {
      if (!mounted) return;
      setState(() => _cached = 0);
    }
  }

  Future<void> _refreshPackaged() async {
    if (!ContentPolicy.remoteCopyrightedEnabled) return;
    final manager = ref.read(bookOfflineManagerProvider);
    if (manager == null) return;
    try {
      final ids = await manager.packagedBookIds();
      if (!mounted) return;
      setState(() => _packaged = ids);
    } on Object {
      if (!mounted) return;
      setState(() => _packaged = const <String>[]);
    }
  }

  Future<void> _clearOfflinePacks() async {
    if (_cleaningPacks) return;
    final manager = ref.read(bookOfflineManagerProvider);
    if (manager == null) return;
    setState(() => _cleaningPacks = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await clearAllOfflinePacks(
        manager,
        deleteFailedReason: t.books.offlineDeleteFailed,
      );
      if (!mounted) return;
      for (final id in result.ids) {
        ref.invalidate(bookOfflineStatusProvider(id));
        ref.invalidate(bookOfflineCoverageProvider(id));
        ref.invalidate(offlinePackStateProvider(id));
      }
      await _refreshCacheCount();
      await _refreshPackaged();
      if (!mounted) return;
      setState(() => _cleaningPacks = false);
      final hint = offlineCleanupHintI18n(result) ?? t.books.offlineCleanupDone;
      messenger.showSnackBar(SnackBar(content: Text(hint)));
    } on Object {
      if (!mounted) return;
      setState(() => _cleaningPacks = false);
      messenger.showSnackBar(
        SnackBar(content: Text(t.books.offlineCleanupFailed)),
      );
    }
  }

  Future<void> _clearCache() async {
    if (_clearing) return;
    setState(() => _clearing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await appLocator<BooksSource>().clearCache();
      if (!mounted) return;
      // 清掉 Riverpod 中的旧正文，避免重进章节命中内存残留。
      ref.invalidate(bookChapterProvider(widget.bookId, widget.chapter));
      setState(() {
        _cached = 0;
        _clearing = false;
      });
      messenger.showSnackBar(SnackBar(content: Text(t.books.cacheCleared)));
    } on Object {
      if (!mounted) return;
      setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current =
        ref.watch(booksControllerProvider).value?.progress.prefs ??
        widget.fallback;
    final controller = widget.controller;
    final managerAvailable = ref.watch(bookOfflineManagerProvider) != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.books.settings,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        _fieldLabel(t.books.readMode),
        SegmentedButton<ReadingMode>(
          segments: [
            ButtonSegment(value: ReadingMode.en, label: Text(t.books.modeEn)),
            ButtonSegment(value: ReadingMode.bi, label: Text(t.books.modeBi)),
            ButtonSegment(value: ReadingMode.zh, label: Text(t.books.modeZh)),
          ],
          selected: <ReadingMode>{current.mode},
          onSelectionChanged: (s) => controller.setMode(s.first),
        ),
        const SizedBox(height: 14),
        _fieldLabel(t.books.fontSize),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i < 5; i++)
              ChoiceChip(
                label: Text('A${i + 1}'),
                selected: current.size == i,
                onSelected: (_) => controller.setSize(i),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _fieldLabel(t.books.lineHeight),
        SegmentedButton<int>(
          segments: [
            ButtonSegment(value: 0, label: Text(t.books.densityCompact)),
            ButtonSegment(value: 1, label: Text(t.books.densityNormal)),
            ButtonSegment(value: 2, label: Text(t.books.densityRelaxed)),
          ],
          selected: <int>{current.leading.clamp(0, 2)},
          onSelectionChanged: (s) => controller.setLeading(s.first),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.books.highlight),
          value: current.highlight,
          onChanged: controller.setHighlight,
        ),
        const Divider(),
        _fieldLabel(t.books.speed),
        Wrap(
          spacing: 6,
          children: [
            for (var i = 0; i < ReadingEngine.speeds.length; i++)
              ChoiceChip(
                label: Text('${ReadingEngine.speeds[i]}×'),
                selected: current.rate.clamp(0, 2) == i,
                onSelected: (_) => controller.setRate(i),
              ),
          ],
        ),
        const SizedBox(height: 14),
        _fieldLabel(t.books.language),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'en', label: Text(t.books.langEn)),
            ButtonSegment(value: 'zh', label: Text(t.books.langZh)),
          ],
          selected: <String>{current.lang},
          onSelectionChanged: (s) => controller.setLang(s.first),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(t.books.ambience),
          value: current.ambience,
          onChanged: controller.setAmbience,
        ),
        Text(
          t.books.ambienceNotReady,
          style: TextStyle(fontSize: 12, color: AppPalette.of(context).muted),
        ),
        const Divider(),
        _fieldLabel(t.books.offline),
        _cacheSummary(),
        const SizedBox(height: 8),
        _OfflinePackSummary(bookId: widget.bookId),
        const SizedBox(height: 8),
        if (offlineCleanupEntryVisible(
          remoteEnabled: ContentPolicy.remoteCopyrightedEnabled,
          managerAvailable: managerAvailable,
          packagedCount: _packaged.length,
        ))
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                t.books.offlinePackagedList.replaceAll(
                  '{ids}',
                  _packaged.join('、'),
                ),
                style: TextStyle(
                  fontSize: 12,
                  color: AppPalette.of(context).muted,
                ),
              ),
              const SizedBox(height: 4),
              OutlinedButton.icon(
                onPressed: _cleaningPacks ? null : _clearOfflinePacks,
                icon: const Icon(Icons.delete_forever_outlined, size: 16),
                label: Text(t.books.offlineCleanupAction),
              ),
            ],
          ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _cached == 0 || _clearing ? null : _clearCache,
            icon: const Icon(Icons.delete_outline, size: 16),
            label: Text(t.books.cacheClear),
          ),
        ),
      ],
    );
  }

  Widget _cacheSummary() {
    final count = _cached;
    if (count == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(
          minHeight: 2,
          color: AppPalette.of(context).accentText,
          backgroundColor: Theme.of(context).dividerColor,
        ),
      );
    }
    if (count == 0) {
      return Text(
        t.books.offlineHint,
        style: TextStyle(fontSize: 12, color: AppPalette.of(context).muted),
      );
    }
    return Text(
      t.books.cachedChapters.replaceAll('{n}', '$count'),
      style: const TextStyle(fontSize: 13),
    );
  }
}

Widget _fieldLabel(String text) => Padding(
  padding: const EdgeInsets.only(bottom: 8, top: 4),
  child: Text(text, style: const TextStyle(fontSize: 13)),
);

/// 整书离线包入口（W3）：预下载全部章节 + 封面 + 场景插画。
///
/// - 授权闸门（release 内部分发构建）关闭或宿主未注册管理器时隐藏；
/// - 下载中显示进度，失败 SnackBar 明确提示，成功显示离线徽标。
class _OfflinePackButton extends ConsumerWidget {
  const _OfflinePackButton({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ContentPolicy.remoteCopyrightedEnabled) return const SizedBox.shrink();
    final manager = ref.watch(bookOfflineManagerProvider);
    if (manager == null) return const SizedBox.shrink();

    final offline = ref.watch(offlinePackStateProvider(book.id)).value;
    final ui = ref.watch(offlinePackDownloaderProvider(book.id));
    final progress = ui.progress;

    ref.listen(offlinePackDownloaderProvider(book.id), (_, next) {
      final result = next.result;
      if (result == null) return;
      final messenger = ScaffoldMessenger.of(context);
      if (result.success) {
        messenger.showSnackBar(SnackBar(content: Text(t.books.offlineDone)));
      } else {
        // X3：容量不足给出专项提示，不再笼统归因为网络问题。
        final hint =
            offlineFailureHint(result) ?? t.books.offlineDownloadFailed;
        messenger.showSnackBar(SnackBar(content: Text(hint)));
      }
    });

    if (progress != null) {
      return Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Center(
          child: Text(
            '${progress.$1}/${progress.$2} ${t.books.chaptersUnit}',
            style: TextStyle(
              fontSize: 12,
              color: AppPalette.of(context).accentText,
            ),
          ),
        ),
      );
    }
    if (offline?.phase == OfflinePackPhase.ready) {
      return IconButton(
        tooltip: t.books.offlineReady,
        icon: Icon(
          Icons.cloud_done_outlined,
          color: AppPalette.of(context).accentText,
        ),
        onPressed: () => ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t.books.offlineDone))),
      );
    }
    if (offline?.phase == OfflinePackPhase.partial) {
      return IconButton(
        tooltip: t.books.offlineRepair.replaceAll(
          '{label}',
          offline!.i18nLabel,
        ),
        icon: Icon(Icons.sync, color: AppPalette.of(context).accentText),
        onPressed: ui.running
            ? null
            : () => ref
                  .read(offlinePackDownloaderProvider(book.id).notifier)
                  .repair(book),
      );
    }
    return IconButton(
      tooltip: t.books.offlineDownload,
      icon: const Icon(Icons.download_outlined),
      onPressed: ui.running
          ? null
          : () => ref
                .read(offlinePackDownloaderProvider(book.id).notifier)
                .download(book),
    );
  }
}

/// 缓存管理面板中的整书离线包覆盖状态（W3）。
class _OfflinePackSummary extends ConsumerWidget {
  const _OfflinePackSummary({required this.bookId});

  final String bookId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ContentPolicy.remoteCopyrightedEnabled) return const SizedBox.shrink();
    final manager = ref.watch(bookOfflineManagerProvider);
    if (manager == null) return const SizedBox.shrink();
    final offline = ref.watch(offlinePackStateProvider(bookId)).value;
    final progress = ref.watch(offlinePackDownloaderProvider(bookId)).progress;
    final muted = TextStyle(fontSize: 12, color: AppPalette.of(context).muted);
    final Widget status;
    if (progress != null) {
      status = Text(
        t.books.offlineDownloading
            .replaceAll('{done}', '${progress.$1}')
            .replaceAll('{total}', '${progress.$2}'),
        style: TextStyle(
          fontSize: 12,
          color: AppPalette.of(context).accentText,
        ),
      );
    } else if (offline == null) {
      status = Text(
        t.books.offlinePackSummary.replaceAll(
          '{status}',
          t.books.offlineNotDownloaded,
        ),
        style: muted,
      );
    } else {
      status = Text(
        t.books.offlinePackSummary.replaceAll('{status}', offline.i18nLabel),
        style: muted,
      );
    }
    // X3：容量说明常驻缓存面板，避免用户对「部分缓存」误判为网络故障。
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        status,
        const SizedBox(height: 4),
        Text(offlineCapacityCaptionI18n(), style: muted),
      ],
    );
  }
}
