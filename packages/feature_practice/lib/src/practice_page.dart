import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'practice_controller.dart';
import 'practice_judge.dart';
import 'practice_metrics.dart';
import 'practice_prefs.dart';
import 'practice_selection.dart';
import 'practice_sets.dart';
import 'specialty_entries.dart';

@RoutePage()
class PracticePage extends ConsumerStatefulWidget {
  const PracticePage({super.key});

  @override
  ConsumerState<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends ConsumerState<PracticePage>
    with WidgetsBindingObserver {
  PracticeMode _mode = PracticeMode.word;
  late PracticeScope _scope;
  DictationSet _set = DictationSet.daily;
  bool _blind = true;
  bool _slow = false;
  bool _showZh = false;
  bool _playing = false;
  String? _audioError;

  final _textController = TextEditingController();
  final _focusNode = FocusNode();

  /// 页面级快捷键焦点：不 autofocus（不抢桌面 shell 首帧焦点），
  /// 输入框未聚焦时也能收到 Space / Ctrl+Enter（事件沿焦点祖先链冒泡）。
  final _pageFocusNode = FocusNode(debugLabel: 'practice-page-shortcuts');
  Timer? _ticker;
  Timer? _autoAdvanceTimer;
  late final AudioPlayer _player;
  StreamSubscription<PlayerState>? _playerSub;

  /// 模式、范围与句集一起作为 provider 参数，切换任一都会重建练习。
  String get _providerKey => practiceKey(_mode, _scope, _set);

  @override
  void initState() {
    super.initState();
    // 回到前台时重新校准计时起点，避免后台时长污染 WPM。
    WidgetsBinding.instance.addObserver(this);
    _scope = defaultPracticeScope(ref.read(progressStoreProvider).progress);
    final prefs = ref.read(dictationPrefsControllerProvider).value;
    if (prefs != null) _applyPrefs(prefs);
    // 偏好异步加载完成后同步一次；ref.listen 只能在 build 中使用。
    _player = AudioPlayer();
    _playerSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed && mounted) {
        setState(() => _playing = false);
      }
    });
    // 每秒刷新一次实时用时 / WPM。
    // provider 是 autoDispose：先判断 mounted 再 ref.read，
    // 避免页面 pop / 切 tab 的瞬间回调抛 UnmountedRefException 或触发无谓重建。
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final s = ref.read(practiceControllerProvider(_providerKey)).value;
      if (s != null && !s.finished) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(practiceControllerProvider(_providerKey).notifier).resyncClock();
    }
  }

  void _applyPrefs(DictationPrefs prefs) {
    if (!mounted) return;
    setState(() {
      _set = prefs.set;
      _blind = prefs.blind;
      _slow = prefs.slow;
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _autoAdvanceTimer?.cancel();
    _playerSub?.cancel();
    _player.dispose();
    _textController.dispose();
    _focusNode.dispose();
    _pageFocusNode.dispose();
    super.dispose();
  }

  void _switch(PracticeMode mode) {
    setState(() {
      _mode = mode;
      _textController.clear();
      _audioError = null;
    });
    ref.invalidate(practiceControllerProvider(_providerKey));
  }

  void _switchScope(PracticeScope scope) {
    setState(() {
      _scope = scope;
      _textController.clear();
    });
    ref.invalidate(practiceControllerProvider(_providerKey));
  }

  void _switchSet(DictationSet set) {
    setState(() {
      _set = set;
      _textController.clear();
    });
    ref.read(dictationPrefsControllerProvider.notifier).setPrefs(set: set);
    ref.invalidate(practiceControllerProvider(_providerKey));
  }

  void _toggleBlind(bool value) {
    setState(() => _blind = value);
    ref.read(dictationPrefsControllerProvider.notifier).setPrefs(blind: value);
  }

  void _toggleSlow(bool value) {
    setState(() => _slow = value);
    ref.read(dictationPrefsControllerProvider.notifier).setPrefs(slow: value);
  }

  String _scopeLabel(PracticeScope scope) => switch (scope) {
    PracticeScope.recent => t.practice.scopeRecent,
    PracticeScope.mistakes => t.practice.scopeMistakes,
    PracticeScope.saved => t.practice.scopeSaved,
    PracticeScope.path => t.practice.scopePath,
  };

  String _setLabel(DictationSet set) => switch (set) {
    DictationSet.daily => t.practice.setDaily,
    DictationSet.ielts => t.practice.setIelts,
    DictationSet.mix => t.practice.setMix,
  };

  void _submit(PracticeController notifier) {
    _autoAdvanceTimer?.cancel();
    notifier.submit();
    // 提交/换题后不抢焦点：输入框只在用户主动点击时才获得焦点。
    // 桌面 shell 的全局快捷键焦点因此不会被练习页首帧抢走。
  }

  /// 六档反馈直接使用 i18n key，判定条件与 practiceFeedback 保持一致。
  String _feedback(PracticeJudgement j) {
    if (j.score == 1.0 && j.hasExtra) return t.practice.judgePerfectAll;
    if (j.score == 1.0) return t.practice.judgeCorrect;
    if (j.allWrongNear) {
      return t.practice.judgeSpelling.replaceAll('{n}', '${j.wrongCount}');
    }
    if (j.score >= 0.8) {
      return j.hasMissed
          ? t.practice.judgeMissing.replaceAll('{r}', '${j.missedCount}')
          : t.practice.judgeReviewMarked;
    }
    if (j.score >= 0.5) return t.practice.judgeSlowCheck;
    return t.practice.judgeSlowHint;
  }

  Future<void> _playCurrent(PracticeState s) async {
    final item = s.current;
    if (item == null) return;
    final source = ref.read(atlasSourceProvider);
    final url = source.audioUrl(item.id, item.audioKind, item.media);
    if (url == null) {
      setState(() => _audioError = t.practice.audioNoRecording);
      return;
    }
    try {
      await _player.setSpeed(_slow ? 0.75 : 1.0);
      await _player.setUrl(url);
      if (!mounted) return;
      ref.read(practiceControllerProvider(_providerKey).notifier).recordPlay();
      setState(() {
        _playing = true;
        _audioError = null;
      });
      await _player.play();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _audioError = t.practice.playFailed;
      });
    }
  }

  void _stopAudio() {
    _player.stop();
    if (mounted) setState(() => _playing = false);
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final s = ref.read(practiceControllerProvider(_providerKey)).value;
    if (s == null || s.mode != PracticeMode.dictation || s.current == null) {
      return KeyEventResult.ignored;
    }
    final kb = HardwareKeyboard.instance;
    final modifier = kb.isControlPressed || kb.isMetaPressed;
    if (modifier &&
        kb.isShiftPressed &&
        event.logicalKey == LogicalKeyboardKey.keyS) {
      _toggleSlow(!_slow);
      return KeyEventResult.handled;
    }
    if (modifier && event.logicalKey == LogicalKeyboardKey.enter) {
      _playCurrent(s);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space &&
        _textController.text.trim().isEmpty) {
      _playCurrent(s);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final provider = practiceControllerProvider(_providerKey);
    final async = ref.watch(provider);

    // 偏好异步加载完成后同步一次；Riverpod 3 要求 ref.listen 只能在 build 中。
    ref.listen(dictationPrefsControllerProvider, (prev, next) {
      final value = next.value;
      if (value != null) _applyPrefs(value);
    });

    // 换题后只同步文本，不抢焦点：是否进入输入状态交给用户点击决定。
    ref.listen(provider.select((a) => a.value?.index), (prev, next) {
      if (prev != next) {
        _textController.text = ref.read(provider).value?.currentInput ?? '';
      }
    });

    final headline = _mode == PracticeMode.dictation
        ? t.practice.headlineDictation
        : t.practice.headlineTyping;

    return Scaffold(
      appBar: AppBar(title: Text(t.practice.title)),
      // 页面级快捷键焦点挂在 body 外层：任何页面内聚焦（含输入框）的按键
      // 都会冒泡到这里；未聚焦输入框时 Space / Ctrl+Enter 同样可用。
      body: Focus(
        key: const ValueKey('practice-page-focus'),
        focusNode: _pageFocusNode,
        onKeyEvent: _onKeyEvent,
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _PracticeErrorView(
            detail: '$e',
            onRetry: () => ref.invalidate(provider),
          ),
          data: (s) => ContentWidth(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    t.practice.eyebrow,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    headline,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    t.practice.notCounted,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<PracticeMode>(
                    segments: [
                      ButtonSegment(
                        value: PracticeMode.word,
                        label: Text(t.practice.word),
                      ),
                      ButtonSegment(
                        value: PracticeMode.sentence,
                        label: Text(t.practice.sentence),
                      ),
                      ButtonSegment(
                        value: PracticeMode.dictation,
                        label: Text(t.practice.dictation),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (v) => _switch(v.first),
                  ),
                  const SizedBox(height: 12),
                  if (_mode == PracticeMode.dictation) ...[
                    _setAndPrefs(s),
                    const SizedBox(height: 12),
                  ] else
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final scope in PracticeScope.values)
                          ChoiceChip(
                            label: Text(_scopeLabel(scope)),
                            selected: _scope == scope,
                            onSelected: (_) => _switchScope(scope),
                          ),
                      ],
                    ),
                  const SizedBox(height: 16),
                  _progressRow(s),
                  const SizedBox(height: 16),
                  if (!s.hasItems)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Text(
                        t.practice.empty,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    )
                  else if (s.finished)
                    _summary(t, s)
                  else ...[
                    _questionCard(context, t, s),
                    const SizedBox(height: 20),
                    // 快捷键（Space 播放 / Ctrl+Enter 重播）已上移到 body 外层的
                    // 页面级 Focus：输入框未聚焦时也能触发（见 _pageFocusNode）。
                    TextField(
                      controller: _textController,
                      focusNode: _focusNode,
                      maxLines:
                          s.mode == PracticeMode.sentence ||
                              s.mode == PracticeMode.dictation
                          ? 3
                          : 1,
                      // 英文输入：练习目标均为英文单词/句子，用 ASCII 可打印
                      // 字符过滤（含空格与常见标点），从源头挡住中文候选；
                      // 关闭自动更正与联想，避免输入法改写答案。
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.text,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'[\x20-\x7E]'),
                        ),
                      ],
                      // 不自动获焦：由用户点击输入框才进入输入状态。
                      readOnly: s.checked,
                      enabled: s.current != null,
                      onChanged: (v) {
                        ref.read(provider.notifier).input(v);
                        if (_mode != PracticeMode.dictation &&
                            shouldPracticeAutoAdvance(
                              v,
                              s.current?.target ?? '',
                            )) {
                          _autoAdvanceTimer?.cancel();
                          _autoAdvanceTimer = Timer(
                            const Duration(
                              milliseconds: kPracticeAutoAdvanceDelayMs,
                            ),
                            () {
                              // autoDispose provider：先 mounted 再 ref.read。
                              if (!mounted) return;
                              final now = ref.read(provider).value;
                              if (now != null &&
                                  !now.finished &&
                                  now.currentInput == v &&
                                  shouldPracticeAutoAdvance(
                                    v,
                                    now.current?.target ?? '',
                                  )) {
                                _submit(ref.read(provider.notifier));
                              }
                            },
                          );
                        } else {
                          _autoAdvanceTimer?.cancel();
                        }
                      },
                      onSubmitted: (_) => _submit(ref.read(provider.notifier)),
                      decoration: InputDecoration(
                        hintText: s.mode == PracticeMode.dictation
                            ? t.practice.typeHint
                            : s.mode == PracticeMode.sentence
                            ? t.practice.dictationHint
                            : '${t.practice.start}（${t.quiz.hint}: ${_hintOf(s)}）',
                        helperText: s.mode == PracticeMode.dictation
                            ? t.practice.blindHintOn
                            : t.practice.blindHintOff,
                      ),
                    ),
                    if (s.checked && s.currentJudgement != null) ...[
                      const SizedBox(height: 12),
                      _judgementView(s.currentJudgement!),
                    ],
                    const SizedBox(height: 12),
                    _statsRow(t, s),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () => _submit(ref.read(provider.notifier)),
                      icon: const Icon(Icons.check),
                      label: Text(
                        s.mode == PracticeMode.dictation
                            ? (s.checked
                                  ? (s.index + 1 >= s.items.length
                                        ? t.practice.seeSummary
                                        : t.practice.nextSentence)
                                  : '${t.practice.checkAnswer} Enter')
                            : (s.index + 1 >= s.items.length
                                  ? t.common.confirm
                                  : t.quiz.next),
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  _specialtyEntries(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _setAndPrefs(PracticeState s) {
    final ieltsWithAudio = s.items
        .where((i) => i.source == DictationSource.ielts && i.audioAvailable)
        .length;
    final notice = dictationAudioNotice(
      set: _set,
      ieltsAudioCount: ieltsWithAudio,
      itemCount: s.items.length,
      deviceFallback: s.items.any(
        (i) => i.source == DictationSource.ielts && !i.audioAvailable,
      ),
    );
    String? note = switch (notice) {
      DictationAudioNotice.partialIelts => t.practice.audioPartial.replaceAll(
        '{n}',
        '$ieltsWithAudio',
      ),
      DictationAudioNotice.deviceFallback => t.practice.audioNoRecordingDevice,
      DictationAudioNotice.dailyFallback => t.practice.audioNoRecordingDaily,
      DictationAudioNotice.none => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final set in DictationSet.values)
              ChoiceChip(
                label: Text(_setLabel(set)),
                selected: _set == set,
                onSelected: (_) => _switchSet(set),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(switch (_set) {
          DictationSet.daily => t.practice.setDailyDesc,
          DictationSet.ielts => t.practice.setIeltsDesc,
          DictationSet.mix => t.practice.setMixDesc,
        }, style: Theme.of(context).textTheme.bodySmall),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(t.practice.blind),
          subtitle: Text(
            _blind ? t.practice.blindOnDesc : t.practice.blindOffDesc,
          ),
          value: _blind,
          onChanged: _toggleBlind,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(t.practice.slow),
          subtitle: Text(t.practice.slowDesc),
          value: _slow,
          onChanged: _toggleSlow,
        ),
        if (note != null)
          Text(note, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text(t.practice.keyHints, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  String _hintOf(PracticeState s) {
    final item = s.current;
    if (item == null) return '';
    return s.mode == PracticeMode.sentence ? item.word : item.zh;
  }

  Widget _progressRow(PracticeState s) {
    final total = s.items.length;
    final current = s.finished ? total : (s.index + 1).clamp(1, total);
    return Row(
      children: [
        Text(
          t.practice.progressItem
              .replaceAll('{current}', '$current')
              .replaceAll('{total}', '$total'),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : (s.finished ? 1 : s.index / total),
          ),
        ),
      ],
    );
  }

  Widget _questionCard(BuildContext context, Translations t, PracticeState s) {
    final item = s.current;
    if (item == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            if (s.mode == PracticeMode.sentence)
              SelectableText(
                item.target,
                style: Theme.of(context).textTheme.headlineSmall,
                textAlign: TextAlign.center,
              )
            else ...[
              if (s.mode == PracticeMode.word) ...[
                Text(item.word, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  '/${item.ipa}/',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (s.mode == PracticeMode.dictation) ...[
                _dictationAudio(item, s),
                const SizedBox(height: 8),
                Text(
                  t.practice.progressPlayCount
                      .replaceAll('{current}', '${s.index + 1}')
                      .replaceAll('{total}', '${s.items.length}')
                      .replaceAll('{plays}', '${s.currentPlayCount}'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (!_blind || s.checked)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '${item.exampleZh.isNotEmpty ? item.exampleZh : item.zh} · '
                      '${t.practice.wordCountPrefix} ${_targetWords(item.target)} ${t.practice.wordCountSuffix}',
                      style: Theme.of(context).textTheme.titleMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    item.zh,
                    style: Theme.of(context).textTheme.titleMedium,
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  int _targetWords(String target) => tokenizePracticeWords(target).length;

  Widget _dictationAudio(PracticeItem item, PracticeState s) {
    final accentLabel = item.accent == 'uk'
        ? t.practice.accentBritish
        : t.practice.accentAmerican;
    return Column(
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _playing
                  ? _stopAudio
                  : (item.audioAvailable ? () => _playCurrent(s) : null),
              icon: Icon(_playing ? Icons.stop : Icons.play_arrow),
              label: Text(_playing ? t.practice.stop : t.practice.play),
            ),
            if (s.currentPlayCount > 0)
              OutlinedButton.icon(
                onPressed: item.audioAvailable ? () => _playCurrent(s) : null,
                icon: const Icon(Icons.replay),
                label: Text(t.practice.replay),
              ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _showZh = !_showZh),
              icon: const Icon(Icons.translate),
              label: Text(_showZh ? t.practice.hideZh : t.practice.showZh),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          '$accentLabel · ${item.source == DictationSource.ielts ? t.practice.sourceIELTS : t.practice.sourceDaily}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (_showZh)
          Text(
            item.exampleZh.isEmpty ? item.zh : item.exampleZh,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        if (_audioError != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              _audioError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    );
  }

  /// 逐词着色 + 明细行 + 脚注（practice-reading.md §1.5）。
  /// 颜色走 AppPalette 语义令牌，深浅主题下都保证对比度。
  Widget _judgementView(PracticeJudgement j) {
    final palette = AppPalette.of(context);
    final spans = <InlineSpan>[];
    for (final op in j.ops) {
      final color = switch (op.kind) {
        PracticeWordOpKind.ok => palette.success,
        PracticeWordOpKind.wrong => palette.danger,
        PracticeWordOpKind.extra => palette.accentText,
        PracticeWordOpKind.missed => palette.muted,
      };
      final text = op.kind == PracticeWordOpKind.missed
          ? (op.target ?? '')
          : (op.typed ?? op.target ?? '');
      if (op.kind == PracticeWordOpKind.wrong && op.target != null) {
        // 错词上方显示原词（§1.5）。
        spans.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  op.target!,
                  style: TextStyle(fontSize: 11, color: palette.danger),
                ),
                Text(text, style: TextStyle(color: color)),
              ],
            ),
          ),
        );
        spans.add(const TextSpan(text: ' '));
      } else {
        spans.add(
          TextSpan(
            text: '$text ',
            style: TextStyle(
              color: color,
              decoration: op.kind == PracticeWordOpKind.missed
                  ? TextDecoration.underline
                  : null,
            ),
          ),
        );
      }
      if (op.variant) {
        spans.add(
          TextSpan(
            text: t.practice.judgeVariant,
            style: TextStyle(fontSize: 11, color: palette.success),
          ),
        );
      } else if (op.near && op.kind == PracticeWordOpKind.wrong) {
        spans.add(
          TextSpan(
            text: t.practice.judgeNear,
            style: TextStyle(fontSize: 11, color: palette.accentText),
          ),
        );
      }
    }

    final missed = j.ops
        .where((o) => o.kind == PracticeWordOpKind.missed)
        .map((o) => o.target)
        .whereType<String>()
        .toList();
    final extras = j.ops
        .where((o) => o.kind == PracticeWordOpKind.extra)
        .map((o) => o.typed)
        .whereType<String>()
        .toList();
    final wrongs = j.ops
        .where((o) => o.kind == PracticeWordOpKind.wrong)
        .toList();
    final details = <String>[];
    if (missed.isNotEmpty) {
      details.add('${t.practice.detailMissed}${missed.join(' ')}');
    }
    for (final op in wrongs) {
      details.add(
        '${t.practice.detailExpected}${op.target ?? ''} · '
        '${t.practice.detailTyped}${op.typed ?? ''}',
      );
    }
    if (extras.isNotEmpty) {
      details.add('${t.practice.detailExtra}${extras.join(' ')}');
    }

    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _feedback(j),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            RichText(
              // 根 TextSpan 给出正文样式，子 span 未显式覆盖的属性（字号/行高）
              // 才能正确继承，不再回落到默认样式。
              text: TextSpan(
                style: Theme.of(context).textTheme.bodyMedium,
                children: spans,
              ),
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 8),
              ...details.map(
                (d) => Text(d, style: Theme.of(context).textTheme.bodySmall),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              '${t.practice.correct} ${j.correct}/${j.total} · '
              '${t.practice.bestRun} ${j.bestRun}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              t.practice.variantFootnote,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _statsRow(Translations t, PracticeState s) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('${t.practice.wpm}: ${s.wpm.round()}'),
        Text('${t.practice.accuracy}: ${(s.accuracy * 100).round()}%'),
        Text('${t.practice.time}: ${(s.totalElapsedMs / 1000).round()}s'),
      ],
    );
  }

  Widget _summary(Translations t, PracticeState s) {
    final typing = s.mode != PracticeMode.dictation;
    final avgPlays = s.items.isEmpty
        ? 0.0
        : s.playCounts.fold<int>(0, (a, b) => a + b) / s.items.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              typing ? t.practice.roundComplete : t.practice.dictationComplete,
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            Text(
              typing
                  ? '${s.wpm.round()} ${t.practice.wordsPerMinute}'
                  : t.practice.dictationSummaryLine
                        .replaceAll('{total}', '${s.items.length}')
                        .replaceAll('{perfect}', '${s.perfectSentences}'),
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: typing
                  ? [
                      StatCard(
                        value: '${s.wpm.round()} ${t.practice.wordsPerMinute}',
                        label: t.practice.wpm,
                      ),
                      StatCard(
                        value: '${(s.accuracy * 100).round()}%',
                        label: t.practice.typingAccuracy,
                      ),
                    ]
                  : [
                      StatCard(
                        value: '${s.bestRun}',
                        label: t.practice.bestRun,
                      ),
                      StatCard(
                        value: avgPlays.toStringAsFixed(1),
                        label: t.practice.avgPlays,
                      ),
                    ],
            ),
            const SizedBox(height: 12),
            Text(
              typing
                  ? t.practice.typingSummaryLine
                        .replaceAll(
                          '{accuracy}',
                          '${(s.accuracy * 100).round()}',
                        )
                        .replaceAll('{total}', '${s.items.length}')
                  : t.practice.avgPlaysLine.replaceAll(
                      '{plays}',
                      avgPlays.toStringAsFixed(1),
                    ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            Text(
              typing
                  ? t.practice.speedNoteTyping
                  : t.practice.speedNoteDictation,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () =>
                  ref.invalidate(practiceControllerProvider(_providerKey)),
              icon: const Icon(Icons.refresh),
              label: Text(t.practice.again),
            ),
          ],
        ),
      ),
    );
  }

  /// 雅思专项入口：同义替换关卡 / 易混词辨析。
  Widget _specialtyEntries() => const SpecialtyEntryButtons();
}

// -----------------------------------------------------------------------------
// 错误态：icon + 友好文案 + 重试（详情降级为次要文本）
// -----------------------------------------------------------------------------

class _PracticeErrorView extends StatelessWidget {
  const _PracticeErrorView({required this.detail, required this.onRetry});

  /// 原始异常串，仅作为次要详情展示。
  final String detail;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: AppPalette.of(context).danger,
            ),
            const SizedBox(height: 14),
            Text(
              t.lookup.error,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              detail,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppPalette.of(context).muted,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(t.common.retry),
            ),
          ],
        ),
      ),
    );
  }
}
