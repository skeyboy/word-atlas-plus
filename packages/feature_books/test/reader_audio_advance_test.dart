import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_books/src/reader_audio.dart';

/// 可编程播放器：不碰平台通道，直接驱动 position / completed 事件。
class _FakePlayer implements ReadingAudioPlayer {
  final StreamController<Duration> _positions =
      StreamController<Duration>.broadcast();
  final StreamController<PlayerState> _states =
      StreamController<PlayerState>.broadcast();

  Duration _position = Duration.zero;

  int plays = 0;
  int pauses = 0;
  int setUrls = 0;
  final List<Duration> seeks = <Duration>[];

  /// 调用顺序（按发生时刻），用于锁定「seek 完成后才 play」。
  final List<String> events = <String>[];

  /// 每次 play() 时播放器所在位置，用于证明起播点就是句子 t0。
  final List<Duration> playPositions = <Duration>[];

  @override
  Stream<Duration> get positionStream => _positions.stream;
  @override
  Stream<PlayerState> get playerStateStream => _states.stream;
  @override
  Duration get position => _position;
  @override
  Duration? get duration => const Duration(seconds: 30);

  @override
  Future<void> setUrl(String url) async {
    setUrls++;
    events.add('setUrl:$url');
    _position = Duration.zero;
  }

  @override
  Future<void> play() async {
    plays++;
    playPositions.add(_position);
    events.add('play@${_position.inMilliseconds}');
  }

  @override
  Future<void> pause() async {
    pauses++;
    events.add('pause');
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    events.add('seek:${position.inMilliseconds}');
    _position = position;
    _positions.add(position);
  }

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> dispose() async {
    await _positions.close();
    await _states.close();
  }

  void emitPosition(Duration position) {
    _position = position;
    _positions.add(position);
  }

  void emitCompleted() {
    _states.add(PlayerState(false, ProcessingState.completed));
  }
}

/// p1 两句（同一 URL）+ p2 一句（不同 URL）。
Chapter _chapter() => const Chapter(
      book: 'b1',
      n: 1,
      label: 'Chapter 1',
      labelZh: '第一章',
      paras: <Paragraph>[
        Paragraph(
          id: 'p1',
          kind: ParagraphKind.p,
          en: 'abcd',
          zh: '甲乙丙丁',
          sents: <SentenceSpan>[
            SentenceSpan(a: 0, b: 2, t0: 0, t1: 1),
            SentenceSpan(a: 2, b: 4, t0: 1, t1: 2),
          ],
          audio: 'audio/b1/1/p1.mp3',
          words: <WordToken>[],
        ),
        Paragraph(
          id: 'p2',
          kind: ParagraphKind.p,
          en: 'ef',
          zh: '戊己',
          sents: <SentenceSpan>[
            SentenceSpan(a: 0, b: 2, t0: 0, t1: 1),
          ],
          audio: 'audio/b1/1/p2.mp3',
          words: <WordToken>[],
        ),
      ],
    );

ReadingEngine _engine(_FakePlayer player) => ReadingEngine(
      audioUrlOf: (pid, {zh = false}) => 'https://test/$pid${zh ? '-zh' : ''}.mp3',
      player: player,
      ensureAudioSession: () async {},
    );

Future<void> _flush() async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // 让 BooksBackgroundAudio._supported() 为 false，避免测试里碰 audio_service。
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });

  test('句尾直接推进下一句：不暂停、不等 80ms 定时器', () async {
    final player = _FakePlayer();
    final engine = _engine(player);
    addTearDown(engine.dispose);
    engine.open(_chapter());
    await engine.play();
    expect(engine.status, ReadingStatus.playing);

    // 第一句 t1=1s：旧实现会 pause + 等 80ms，此处应立即换到第 2 句。
    player.emitPosition(const Duration(milliseconds: 1000));
    await _flush();

    expect(engine.index, 1, reason: '不能依赖 Future.delayed 才推进句子');
    expect(engine.status, ReadingStatus.playing);
    expect(player.pauses, 0, reason: '连续播放时不能把播放器暂停');
    expect(player.setUrls, 1, reason: '同段落内复用同一音频 URL');
    expect(
      player.seeks.last,
      const Duration(milliseconds: 1000),
      reason: '下一句必须从 t0 起播，不能沿用上一句的越界位置',
    );

    // 第二句结束后跨到 p2（不同 URL）：仍然不暂停。
    player.emitPosition(const Duration(milliseconds: 2000));
    await _flush();

    expect(engine.index, 2);
    expect(engine.status, ReadingStatus.playing);
    expect(player.pauses, 0);
    expect(player.setUrls, 2);
    expect(player.seeks.last, const Duration(milliseconds: 0),
        reason: '每句从句首起播，句尾检测误差不能吃掉下一句开头');
  });

  test('句首不被吞：seek 目标恒等于句子 t0，且 seek 完成后才 play', () async {
    final player = _FakePlayer();
    final engine = _engine(player);
    addTearDown(engine.dispose);
    engine.open(_chapter());
    await engine.play();

    // 起播链路：装载 → 定位句首 → 起播，中间没有 pause、没有等待。
    expect(player.events, <String>[
      'setUrl:https://test/p1.mp3',
      'seek:0',
      'play@0',
    ]);

    player.emitPosition(const Duration(milliseconds: 600));
    await _flush();
    expect(engine.index, 0, reason: '句内不推进');

    player.emitPosition(const Duration(milliseconds: 1000));
    await _flush();

    // 同段换句：复用 URL，定位到第二句 t0=1000ms 后立即起播。
    expect(
      player.events,
      <String>[
        'setUrl:https://test/p1.mp3',
        'seek:0',
        'play@0',
        'seek:1000',
        'play@1000',
      ],
      reason: 'seek 必须在 play 之前完成，起播位置就是句子 t0（没有前置余量/延迟）',
    );

    // 跨段换句：先装载新 URL，再定位 t0，最后起播。
    player.emitPosition(const Duration(milliseconds: 2000));
    await _flush();
    expect(
      player.events.skip(5).toList(),
      <String>['setUrl:https://test/p2.mp3', 'seek:0', 'play@0'],
      reason: '换段时同样先完成 setUrl + seek 再起播，不能用未装载的播放器起播',
    );
    expect(player.playPositions.last, Duration.zero);
  });

  test('播放器 completed 事件同样直接推进，不经过定时器', () async {
    final player = _FakePlayer();
    final engine = _engine(player);
    addTearDown(engine.dispose);
    engine.open(_chapter());
    await engine.play();

    player.emitCompleted();
    await _flush();

    expect(engine.index, 1);
    expect(player.pauses, 0);
  });

  test('最后一句结束才暂停并置 finished', () async {
    final player = _FakePlayer();
    final engine = _engine(player);
    addTearDown(engine.dispose);
    engine.open(_chapter());
    await engine.play();

    player.emitPosition(const Duration(milliseconds: 1000));
    await _flush();
    player.emitPosition(const Duration(milliseconds: 2000));
    await _flush();
    expect(engine.index, 2);
    expect(engine.status, ReadingStatus.playing);

    player.emitPosition(const Duration(milliseconds: 1000));
    await _flush();
    expect(engine.status, ReadingStatus.finished);
    expect(player.pauses, 1);
  });

  test('非 playing 状态忽略位置事件（中断暂停后不自愈推进）', () async {
    final player = _FakePlayer();
    final engine = _engine(player);
    addTearDown(engine.dispose);
    engine.open(_chapter());
    await engine.play();
    await engine.pause();
    expect(engine.status, ReadingStatus.paused);

    player.emitPosition(const Duration(milliseconds: 1000));
    player.emitCompleted();
    await _flush();

    expect(engine.index, 0, reason: '暂停期间不应因迟到事件偷偷切句');
    expect(engine.status, ReadingStatus.paused);
    expect(player.pauses, 1);
  });
}
