import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';

import 'audio_session_config.dart';
import 'background_audio.dart';

/// 一句待朗读的句子：来自段落的 sents/zhSents 与对应音频 URL。
class ReadingSentence {
  const ReadingSentence({
    required this.pid,
    required this.index,
    required this.a,
    required this.b,
    required this.t0,
    required this.t1,
    required this.url,
    required this.isZh,
    required this.text,
  });

  final String pid;

  /// 句子在段落内的序号（对应 sents 下标）。
  final int index;

  /// 段落文本内的字符区间。
  final int a;
  final int b;

  /// 音频内的时间区间（秒）。
  final double t0;
  final double t1;

  final String url;
  final bool isZh;

  /// 句子文本，供全屏聆听直接展示。
  final String text;

  bool containsTime(double seconds) => seconds >= t0 && seconds < t1;
}

/// 句级朗读队列：遍历段落，对有音频的段落按句子区间展开。
/// `lang` 为 `zh` 时使用 zhSents + audioZh，否则 sents + audio。
List<ReadingSentence> buildReadingQueue(
  Chapter chapter,
  String lang,
  String? Function(String pid, {bool zh}) audioUrlOf,
) {
  final useZh = lang == 'zh';
  final queue = <ReadingSentence>[];
  for (final para in chapter.paras) {
    final url = audioUrlOf(para.id, zh: useZh);
    if (url == null || url.isEmpty) continue;
    final spans = useZh ? (para.zhSents ?? const <SentenceSpan>[]) : para.sents;
    final text = useZh ? para.zh : para.en;
    for (var i = 0; i < spans.length; i++) {
      final s = spans[i];
      final t0 = s.t0;
      final t1 = s.t1;
      if (t0 == null || t1 == null || t1 <= t0) continue;
      final a = s.a.clamp(0, text.length);
      final b = s.b.clamp(a, text.length);
      queue.add(
        ReadingSentence(
          pid: para.id,
          index: i,
          a: a,
          b: b,
          t0: t0,
          t1: t1,
          url: url,
          isZh: useZh,
          text: text.substring(a, b),
        ),
      );
    }
  }
  return queue;
}

/// 朗读状态。
enum ReadingStatus { idle, loading, playing, paused, finished, unavailable }

/// 朗读引擎依赖的最小播放器表面。
///
/// 生产实现是 [JustAudioReadingPlayer]（just_audio）；测试注入 fake 后可
/// 精确驱动 position / completed 事件，验证句间推进不依赖 UI isolate 的
/// 定时器。
abstract interface class ReadingAudioPlayer {
  Stream<Duration> get positionStream;
  Stream<PlayerState> get playerStateStream;
  Duration get position;
  Duration? get duration;

  Future<void> setUrl(String url);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> dispose();
}

/// 生产播放器：just_audio 的薄适配。
class JustAudioReadingPlayer implements ReadingAudioPlayer {
  JustAudioReadingPlayer() : _player = AudioPlayer(handleInterruptions: false);

  // 中断统一由 AudioSessionCoordinator 处理（暂停 + UI 提示，用户手动恢复）；
  // 关闭 just_audio 内建处理，避免其中断结束时自动 play() 与句级状态失配。
  final AudioPlayer _player;

  @override
  Stream<Duration> get positionStream => _player.positionStream;
  @override
  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  @override
  Duration get position => _player.position;
  @override
  Duration? get duration => _player.duration;
  @override
  Future<void> setUrl(String url) => _player.setUrl(url);
  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> seek(Duration position) => _player.seek(position);
  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);
  @override
  Future<void> dispose() => _player.dispose();
}

/// 朗读引擎：句级队列。
///
/// 每句播放流程：setUrl（按 URL 缓存）→ seek(t0) → play →
/// 监听 positionStream，到达 t1 后直接接下一句（不暂停、不等定时器）；
/// 加载/解码失败进入 [ReadingStatus.unavailable]，不抛异常。
class ReadingEngine extends ChangeNotifier {
  ReadingEngine({
    required this.audioUrlOf,
    ReadingAudioPlayer? player,
    Future<void> Function()? ensureAudioSession,
  })  : _player = player ?? JustAudioReadingPlayer(),
        _ensureAudioSession =
            ensureAudioSession ?? AudioSessionCoordinator.instance.ensureConfigured {
    _player.positionStream.listen(_onPosition);
    _player.playerStateStream.listen(_onPlayerState);
    AudioSessionCoordinator.instance.addListener(_onSystemInterrupt);
  }

  final String? Function(String pid, {bool zh}) audioUrlOf;

  final ReadingAudioPlayer _player;

  /// 首次播放前配置音频会话；测试可注入空实现避开平台通道。
  final Future<void> Function() _ensureAudioSession;

  static const List<double> speeds = <double>[0.8, 1.0, 1.2];
  static const List<String> langs = <String>['en', 'zh'];

  Chapter? _chapter;
  List<ReadingSentence> _queue = const <ReadingSentence>[];
  final Map<String, Paragraph> _paras = <String, Paragraph>{};
  int _index = 0;
  ReadingStatus _status = ReadingStatus.idle;
  String _lang = 'en';
  double _speed = 1.0;
  WordTiming? _word;
  String? _loadedUrl;
  int _generation = 0;
  bool _advancing = false;
  bool _disposed = false;
  bool _interrupted = false;
  bool _backgroundBound = false;

  /// 恢复位置时的句内偏移（毫秒）；仅对下一次 [play] 生效。
  int? _resumeOffsetMs;

  bool get hasAudio => _queue.isNotEmpty;

  /// 是否因系统中断 / 拔耳机被暂停；UI 据此提示一次。
  bool get interrupted => _interrupted;
  List<ReadingSentence> get queue => _queue;
  int get index => _index;
  ReadingStatus get status => _status;
  String get lang => _lang;
  double get speed => _speed;
  WordTiming? get activeWord => _word;
  double get positionSeconds => _player.position.inMilliseconds / 1000.0;

  /// 尚未消费的恢复偏移（毫秒）；无恢复位置时为 null。
  int? get resumeOffsetMs => _resumeOffsetMs;
  Paragraph? paragraphOf(String pid) => _paras[pid];

  ReadingSentence? get current {
    if (_queue.isEmpty) return null;
    return _queue[_index.clamp(0, _queue.length - 1)];
  }

  /// 装载章节并按当前语言重建队列；不自动播放。
  void open(Chapter chapter, {String lang = 'en'}) {
    _chapter = chapter;
    _lang = lang;
    _paras
      ..clear()
      ..addEntries(chapter.paras.map((p) => MapEntry(p.id, p)));
    _queue = buildReadingQueue(chapter, lang, audioUrlOf);
    _index = 0;
    _word = null;
    _loadedUrl = null;
    _resumeOffsetMs = null;
    _status = ReadingStatus.idle;
    _generation++;
    notifyListeners();
  }

  /// 按 `pid` + 段内句序查找队列下标；找不到返回 null。
  int? indexOfSentence({required String pid, required int sentence}) {
    for (var i = 0; i < _queue.length; i++) {
      final s = _queue[i];
      if (s.pid == pid && s.index == sentence) return i;
    }
    return null;
  }

  /// 恢复到指定句，并把 [offsetMs] 留到下次播放时 seek；不自动播放。
  ///
  /// 恢复只重建定位，不改 bind/publish 语义：状态置 paused，用户点播放后
  /// 走原有 [play] 路径，`_resumeOffsetMs` 在装载完成后消费一次。
  void restoreAt(int index, {int offsetMs = 0}) {
    if (_queue.isEmpty || _disposed) return;
    _generation++;
    _index = index.clamp(0, _queue.length - 1);
    _word = null;
    _resumeOffsetMs = offsetMs < 0 ? 0 : offsetMs;
    _status = ReadingStatus.paused;
    notifyListeners();
  }

  Future<void> play() async {
    if (_queue.isEmpty || _disposed) return;
    _ensureBackgroundBound();
    if (_status == ReadingStatus.finished) _index = 0;
    _interrupted = false;
    final gen = ++_generation;
    _status = ReadingStatus.loading;
    notifyListeners();
    final sentence = current!;
    final resumeOffsetMs = _resumeOffsetMs;
    try {
      await _ensureAudioSession();
      await _ensureLoaded(sentence.url);
      if (gen != _generation || _disposed) return;
      _resumeOffsetMs = null;
      final pos = _player.position.inMilliseconds / 1000.0;
      final pending = resumeOffsetMs == null
          ? null
          : sentence.t0 + resumeOffsetMs / 1000.0;
      final from = pending != null
          ? pending.clamp(sentence.t0, sentence.t1)
          : (pos < sentence.t0 || pos >= sentence.t1)
          ? sentence.t0
          : pos;
      await _player.seek(Duration(milliseconds: (from * 1000).round()));
      if (gen != _generation || _disposed) return;
      await _player.setSpeed(_speed);
      if (gen != _generation || _disposed) return;
      // just_audio 的 play() Future 在播放结束或暂停时才完成；若 await 后才
      // 置 playing，completed 事件到达时状态仍是 loading 会被忽略，表现为
      // 「PLAYING 但句子停在边界、position 不再推进」（DEF-01）。先提交状态，
      // 再让播放 Future 在后台运行，由 _onPlayerState / _onPosition 推进句子。
      _status = ReadingStatus.playing;
      notifyListeners();
      _publish();
      unawaited(
        _player.play().catchError((Object _) {
          if (gen != _generation || _disposed) return;
          _loadedUrl = null;
          _status = ReadingStatus.unavailable;
          notifyListeners();
          _publish();
        }),
      );
    } on Object {
      if (gen != _generation || _disposed) return;
      _loadedUrl = null;
      _status = ReadingStatus.unavailable;
      notifyListeners();
      _publish();
    }
  }

  Future<void> pause() async {
    if (_disposed) return;
    _generation++;
    _advancing = false;
    await _player.pause();
    if (_disposed) return;
    _word = null;
    if (_status == ReadingStatus.playing || _status == ReadingStatus.loading) {
      _status = ReadingStatus.paused;
    }
    notifyListeners();
    _publish();
  }

  Future<void> toggle() async {
    if (_status == ReadingStatus.playing || _status == ReadingStatus.loading) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> next() => _step(1);

  Future<void> previous() {
    if (_index == 0) return play();
    return _step(-1);
  }

  Future<void> seekTo(int i) async {
    if (_queue.isEmpty || _disposed) return;
    _index = i.clamp(0, _queue.length - 1);
    _word = null;
    _resumeOffsetMs = null;
    notifyListeners();
    await play();
  }

  Future<void> _step(int delta) async {
    if (_queue.isEmpty || _disposed) return;
    _resumeOffsetMs = null;
    final nextIndex = (_index + delta).clamp(0, _queue.length - 1);
    if (nextIndex == _index && delta > 0) {
      _status = ReadingStatus.finished;
      await _player.pause();
      notifyListeners();
      _publish();
      return;
    }
    _index = nextIndex;
    _word = null;
    notifyListeners();
    await play();
  }

  /// 循环切换速度 0.8 → 1.0 → 1.2；播放中即时生效。
  Future<void> cycleSpeed() {
    final i = speeds.indexOf(_speed);
    return setSpeed(speeds[(i + 1) % speeds.length]);
  }

  Future<void> setSpeed(double speed) async {
    _speed = speed;
    if (_status == ReadingStatus.playing) {
      try {
        await _player.setSpeed(speed);
      } on Object {
        // 变速失败不中断播放，下一句会重新 setRate。
      }
    }
    notifyListeners();
  }

  /// 切换朗读语言：重建队列并回到开头（不自动播放）。
  Future<void> setLang(String lang) async {
    final chapter = _chapter;
    if (chapter == null || lang == _lang || _disposed) return;
    if (!langs.contains(lang)) return;
    await pause();
    _lang = lang;
    _queue = buildReadingQueue(chapter, lang, audioUrlOf);
    _index = 0;
    _word = null;
    _loadedUrl = null;
    _resumeOffsetMs = null;
    _status = ReadingStatus.idle;
    notifyListeners();
  }

  Future<void> _ensureLoaded(String url) async {
    if (_loadedUrl == url) return;
    await _player.setUrl(url);
    _loadedUrl = url;
  }

  void _onPosition(Duration d) {
    if (_disposed || _status != ReadingStatus.playing || _queue.isEmpty) return;
    final sentence = current!;
    final pos = d.inMilliseconds / 1000.0;
    _updateWord(sentence, pos);
    if (pos >= sentence.t1) _advance();
  }

  void _onPlayerState(PlayerState state) {
    if (_disposed || _status != ReadingStatus.playing) return;
    if (state.processingState == ProcessingState.completed) {
      _advance();
    }
  }

  /// 当前句结束：直接接下一句，不暂停、不等待定时器。
  ///
  /// 旧实现是 `pause() → Future.delayed(80ms) → play()`，注释写的是「避免
  /// 下一句开头被吞」。但它并没有为句首做任何准备：pause 之后 [play] 仍然走
  /// `_ensureLoaded → seek(t0)`，定位目标与现在完全一致，那 80ms 只是让播放器
  /// 停在原地——既补不了前置音频，也挡不住切后台时 Timer 被挂起。
  /// 更糟的是 pause() 会 publish `playing: false`：Android 侧释放前台服务、
  /// iOS 侧音频会话失活，那 80ms Timer 常常不再被调度，表现为句尾永久停住。
  ///
  /// 现在是「先准备、后起播」：`setUrl`（仅跨段）→ `seek(t0)` 完成 → `play()`。
  /// 句首不会被吞的依据：
  /// - `t0` 就是该句首词的起点（线上全书 3004 句里 `t0` 与首词 `t0` 完全相等，
  ///   句间静音中位数 0.76s），句首本身没有「可以等」的前置余量；
  /// - seek 是精确定位（iOS 用 kCMTimeZero 容差，Android 走 ExoPlayer seekTo），
  ///   不会把起播点推到 `t0` 之后；
  /// - 起播点只由 seek 位置决定，多等 80ms 不改变输出的音频样本。
  /// 句间静音仍由 `seek(t0)` 跳过，与旧实现一致。
  Future<void> _advance() async {
    if (_advancing || _disposed) return;
    _advancing = true;
    if (_index + 1 >= _queue.length) {
      _advancing = false;
      _status = ReadingStatus.finished;
      _word = null;
      notifyListeners();
      _publish();
      await _player.pause();
      return;
    }
    _index++;
    _word = null;
    // 从句首起播，避免「句尾检测略晚」吃掉下一句开头几十毫秒。
    _resumeOffsetMs = 0;
    _advancing = false;
    notifyListeners();
    await play();
  }

  /// 依据 wt/zwt 计算当前逐词时间，供 karaoke 高亮。
  void _updateWord(ReadingSentence sentence, double pos) {
    final para = _paras[sentence.pid];
    if (para == null) return;
    final timings = sentence.isZh ? para.zwt : para.wt;
    if (timings == null) {
      if (_word != null) {
        _word = null;
        notifyListeners();
      }
      return;
    }
    WordTiming? hit;
    for (final t in timings) {
      if (pos >= t.t0 && pos < t.t1) {
        hit = t;
        break;
      }
    }
    final changed = (hit?.a != _word?.a) || (hit?.b != _word?.b);
    if (changed) {
      _word = hit;
      notifyListeners();
    }
  }

  /// 系统中断（来电 / 其他 App 抢占）或拔耳机：暂停并标记，供 UI 提示一次。
  void _onSystemInterrupt() {
    if (_disposed) return;
    if (!AudioSessionCoordinator.instance.interrupted) {
      // 中断结束：仅刷新状态，不自动续播。
      notifyListeners();
      return;
    }
    _interrupted = true;
    final active =
        _status == ReadingStatus.playing || _status == ReadingStatus.loading;
    if (active) {
      unawaited(pause());
    } else {
      notifyListeners();
    }
  }

  /// 首次播放前注册媒体通知控制回调（BK-19 后台播放）。
  void _ensureBackgroundBound() {
    if (_backgroundBound) return;
    _backgroundBound = true;
    BooksBackgroundAudio.instance.bind(
      BooksAudioHandlerCallbacks(
        onPlay: () => unawaited(play()),
        onPause: () => unawaited(pause()),
        onNext: () => unawaited(next()),
        onPrev: () => unawaited(previous()),
        onSeek: (d) => unawaited(_seekToPosition(d)),
      ),
    );
  }

  /// 通知栏拖动进度条：按目标时间定位到所在句后从该位置续播。
  Future<void> _seekToPosition(Duration d) async {
    if (_queue.isEmpty || _disposed) return;
    final sec = d.inMilliseconds / 1000.0;
    var i = _index;
    var found = false;
    for (var k = 0; k < _queue.length; k++) {
      if (_queue[k].containsTime(sec)) {
        i = k;
        found = true;
        break;
      }
    }
    if (!found) {
      i = sec < _queue.first.t0 ? 0 : _queue.length - 1;
    }
    if (i != _index) {
      _index = i;
      _word = null;
      notifyListeners();
    }
    await play();
  }

  /// 把播放状态镜像到系统媒体通知（不可用时 no-op）。
  void _publish() {
    if (_disposed) return;
    final chapter = _chapter;
    final sentence = current;
    BooksBackgroundAudio.instance.publish(
      id: '${chapter?.book ?? ''}:${chapter?.n ?? 0}',
      title: chapter?.titleZh ?? '第 ${chapter?.n ?? 0} 章',
      subtitle: sentence?.text ?? '',
      playing: _status == ReadingStatus.playing,
      position: _player.position,
      duration: _player.duration ?? Duration.zero,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    unawaited(BooksBackgroundAudio.instance.idle());
    BooksBackgroundAudio.instance.unbind();
    AudioSessionCoordinator.instance.removeListener(_onSystemInterrupt);
    _player.dispose();
    super.dispose();
  }
}
