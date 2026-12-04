import 'dart:async';
import 'dart:math';

import 'package:auto_route/auto_route.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_galaxy/feature_galaxy.dart'
    hide pendingLearnIdsProvider;
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'learn_controller.dart';
import 'pending_learn_ids.dart';

@RoutePage()
class LearnPage extends ConsumerStatefulWidget {
  const LearnPage({super.key, this.ids = ''});

  /// 逗号连接的词 id（auto_route 便于传参）；为空时恢复/新建今日会话。
  final String ids;

  @override
  ConsumerState<LearnPage> createState() => _LearnPageState();
}

class _LearnPageState extends ConsumerState<LearnPage>
    with WidgetsBindingObserver {
  /// 当前使用的 provider key，build 时同步更新，生命周期回调直接复用。
  String? _learnKey;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    // removeObserver 已在 dispose 中执行，mounted 额外防止卸载后回调误触发。
    if (!mounted || lifecycle != AppLifecycleState.resumed) return;
    final key = _learnKey;
    if (key == null) return;
    ref.read(learnControllerProvider(key).notifier).resyncClock();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final key = widget.ids.isNotEmpty
        ? widget.ids
        : ref.watch(pendingLearnIdsProvider);
    _learnKey = key;
    final async = ref.watch(learnControllerProvider(key));
    // 只有真正从既有会话的中途恢复才叫「继续学习」；
    // 「再学 5 个新词」虽然 ids 为空，但会话是新开的。
    final resuming = key.isEmpty && (async.value?.session.index ?? 0) > 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(resuming ? t.today.kContinue : t.today.start),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.router.pop(),
        ),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (s) =>
            s.finished ? _done(context, s, t) : _body(context, ref, key, s, t),
      ),
    );
  }

  Widget _body(
    BuildContext context,
    WidgetRef ref,
    String key,
    LearnState s,
    Translations t,
  ) {
    final step = s.step;
    if (step == null) return const SizedBox.shrink();
    final total = max(1, s.session.steps.length);
    return Focus(
      autofocus: true,
      onKeyEvent: (node, event) => _onKey(context, ref, key, s, event)
          ? KeyEventResult.handled
          : KeyEventResult.ignored,
      child: SafeArea(
        child: ContentWidth(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(
                  value: (s.session.index + (s.revealed ? 1 : 0)) / total,
                ),
                const SizedBox(height: 8),
                Text(
                  '${s.session.index + 1} / $total',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
                switch (step) {
                  StudyIntro() => _intro(context, ref, key, s, step.id, t),
                  StudyQuiz() => _quiz(context, ref, key, s, step, t),
                  _ => const SizedBox.shrink(),
                },
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 桌面端键盘：1~4 选对应选项；Enter/Space 在揭示后推进（专家模式按推荐等级评分）；Esc 关闭页面。
  bool _onKey(
    BuildContext context,
    WidgetRef ref,
    String key,
    LearnState s,
    KeyEvent event,
  ) {
    if (event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      context.router.pop();
      return true;
    }
    final step = s.step;
    if (step == null) return false;
    final notifier = ref.read(learnControllerProvider(key).notifier);

    const numberKeys = <LogicalKeyboardKey>[
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.numpad1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.numpad2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.numpad3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.numpad4,
    ];
    final keyIndex = numberKeys.indexOf(event.logicalKey);
    if (keyIndex >= 0) {
      if (s.revealed || step is! StudyQuiz || step.kind == QuizKind.spell)
        return false;
      final optionIndex = keyIndex ~/ 2;
      if (optionIndex >= s.options.length) return false;
      notifier.select(s.options[optionIndex]);
      return true;
    }

    if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter ||
        event.logicalKey == LogicalKeyboardKey.space) {
      if (step is StudyIntro) {
        unawaited(notifier.next());
        return true;
      }
      if (step is StudyQuiz && s.revealed) {
        unawaited(notifier.autoRate(delay: Duration.zero, force: true));
        return true;
      }
    }
    return false;
  }

  // -------------------------------------------------------------------------
  // 初见词卡（intro）
  // -------------------------------------------------------------------------

  Widget _intro(
    BuildContext context,
    WidgetRef ref,
    String key,
    LearnState s,
    String id,
    Translations t,
  ) {
    final word = s.byId[id];
    if (word == null) return Text(id, textAlign: TextAlign.center);
    final entry = s.entries[id];
    final source = ref.read(atlasSourceProvider);
    final notifier = ref.read(learnControllerProvider(key).notifier);
    // 插画风格与图鉴/词卡统一跟随 AppSettings.illus。
    final illusUrl = ref.watch(illusImageUrlProvider((id: id, thumb: false)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (MediaFlag.has(word.media, MediaFlag.img))
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: CachedNetworkImage(
              imageUrl: illusUrl,
              height: 200,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => const SizedBox(height: 200),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          word.word,
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          '/${word.ipa}/',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Center(
          child: _AudioButtons(
            key: ValueKey('audio-$id-intro'),
            urls: {
              if (MediaFlag.has(word.media, MediaFlag.uk))
                'uk': source.audioUrl(id, 'uk', word.media),
              if (MediaFlag.has(word.media, MediaFlag.us))
                'us': source.audioUrl(id, 'us', word.media),
              if (MediaFlag.has(word.media, MediaFlag.ex))
                'ex': source.audioUrl(id, 'ex', word.media),
            },
          ),
        ),
        const SizedBox(height: 16),
        Text(
          word.zh,
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        if (entry != null) ...[
          const SizedBox(height: 16),
          for (final sense in entry.senses)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                [
                  sense.pos,
                  sense.zh,
                  sense.en,
                ].where((e) => e.isNotEmpty).join('  '),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          const SizedBox(height: 8),
          for (final ex in entry.ex)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(ex.en, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 2),
                  Text(ex.zh, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(onPressed: notifier.next, child: Text(t.quiz.knownIt)),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // 练习题（quiz：meaning / listen / picture / spell）
  // -------------------------------------------------------------------------

  Widget _quiz(
    BuildContext context,
    WidgetRef ref,
    String key,
    LearnState s,
    StudyQuiz step,
    Translations t,
  ) {
    final id = step.id;
    final word = s.byId[id];
    final entry = s.currentEntry;
    final kind = step.kind;
    final label = switch (kind) {
      QuizKind.meaning => t.quiz.meaning,
      QuizKind.picture => t.quiz.picture,
      QuizKind.listen => t.quiz.listen,
      QuizKind.spell => t.quiz.spell,
    };
    final source = ref.read(atlasSourceProvider);
    final scheduler = ref.watch(fsrsSchedulerProvider);
    final card = ref.watch(progressStoreProvider).progress.cards[id];
    final preview = scheduler.preview(card, DateTime.now());
    final notifier = ref.read(learnControllerProvider(key).notifier);
    final media = word?.media ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 16),
        _prompt(context, s, step, source, t),
        const SizedBox(height: 24),
        if (kind != QuizKind.spell)
          for (var i = 0; i < s.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OutlinedButton(
                onPressed: s.revealed
                    ? null
                    : () => notifier.select(s.options[i]),
                style: OutlinedButton.styleFrom(
                  backgroundColor: s.revealed && s.options[i] == id
                      ? AppPalette.of(context).success.withValues(alpha: 0.2)
                      : s.revealed && s.options[i] == s.selected
                      ? AppPalette.of(context).danger.withValues(alpha: 0.2)
                      : null,
                ),
                child: _optionLabel(
                  context,
                  index: i,
                  showKeyHint: Responsive.of(context) != ScreenSize.compact,
                  label: kind == QuizKind.picture
                      ? (s.byId[s.options[i]]?.word ?? s.options[i])
                      : (s.byId[s.options[i]]?.zh ?? s.options[i]),
                ),
              ),
            )
        else
          _SpellInput(
            key: ValueKey('spell-$id'),
            enabled: !s.revealed,
            onSubmit: notifier.submitSpell,
          ),
        if (s.hintText != null) ...[
          const SizedBox(height: 8),
          Text(
            '${t.quiz.hint}：${s.hintText}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (s.revealed) ...[
          const SizedBox(height: 12),
          Card(
            color:
                (s.correct
                        ? AppPalette.of(context).success
                        : AppPalette.of(context).danger)
                    .withValues(alpha: 0.1),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        s.correct
                            ? Icons.check_circle_outline
                            : Icons.cancel_outlined,
                        size: 20,
                        color: s.correct
                            ? AppPalette.of(context).success
                            : AppPalette.of(context).danger,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        s.correct ? t.quiz.correct : t.quiz.wrong,
                        style: TextStyle(
                          color: s.correct
                              ? AppPalette.of(context).success
                              : AppPalette.of(context).danger,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  if (word != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      t.quiz.correctAnswer
                          .replaceAll('{word}', word.word)
                          .replaceAll('{ipa}', word.ipa)
                          .replaceAll('{zh}', word.zh),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ],
                  if (entry != null) ...[
                    const SizedBox(height: 6),
                    for (final sense in entry.senses.take(2))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          [
                            sense.pos,
                            sense.zh,
                            sense.en,
                          ].where((e) => e.isNotEmpty).join('  '),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    if (entry.ex.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        entry.ex.first.en,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Text(
                        entry.ex.first.zh,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                  if (word != null &&
                      (!s.correct ||
                          kind == QuizKind.spell ||
                          kind == QuizKind.listen)) ...[
                    const SizedBox(height: 8),
                    Center(
                      child: _AudioButtons(
                        key: ValueKey('audio-$id-answer'),
                        urls: {
                          if (MediaFlag.has(media, MediaFlag.uk))
                            'uk': source.audioUrl(id, 'uk', media),
                          if (MediaFlag.has(media, MediaFlag.us))
                            'us': source.audioUrl(id, 'us', media),
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (s.settings.expertRating) ...[
            const SizedBox(height: 16),
            Text(
              // practice 语义：FSRS preview 间隔对不计入进度的会话有误导。
              s.session.progressExempt
                  ? t.quiz.practiceNoProgress
                  : t.quiz.nextInterval,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final g in const [
                  Rating.again,
                  Rating.hard,
                  Rating.good,
                  Rating.easy,
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: OutlinedButton(
                        onPressed: () => unawaited(notifier.rate(g)),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: s.recommendedGrade == g
                              ? AppPalette.of(context).accentSoft
                              : null,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(switch (g) {
                              Rating.again => t.quiz.again,
                              Rating.hard => t.quiz.hard,
                              Rating.good => t.quiz.good,
                              _ => t.quiz.easy,
                            }, style: Theme.of(context).textTheme.titleMedium),
                            Text(
                              // practice 语义：不展示 FSRS 间隔，明示不计入进度。
                              s.session.progressExempt
                                  ? t.practice.noProgress
                                  : scheduler.formatInterval(
                                      Duration(milliseconds: preview[g] ?? 0),
                                    ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.quiz.nextSoon,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                FilledButton(
                  onPressed: () =>
                      unawaited(notifier.autoRate(delay: Duration.zero)),
                  child: Text(t.quiz.next),
                ),
              ],
            ),
          ],
        ] else ...[
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton.icon(
                onPressed: notifier.hint,
                icon: const Icon(Icons.lightbulb_outline, size: 18),
                label: Text(t.quiz.hint),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: notifier.reveal,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: Text(t.quiz.revealAnswer),
              ),
            ],
          ),
        ],
      ],
    );
  }

  /// 宽屏选项左侧显示 1–4 键位角标，与键盘 1~4 选答案对应；窄屏不展示。
  Widget _optionLabel(
    BuildContext context, {
    required int index,
    required bool showKeyHint,
    required String label,
  }) {
    if (!showKeyHint || index > 3) return Text(label);
    return Row(
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppPalette.of(context).accentSoft,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            '${index + 1}',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppPalette.of(context).onAccentSoft,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(label, textAlign: TextAlign.center)),
      ],
    );
  }

  Widget _prompt(
    BuildContext context,
    LearnState s,
    StudyQuiz step,
    AtlasSource source,
    Translations t,
  ) {
    final id = step.id;
    final word = s.byId[id];
    final media = word?.media ?? 0;
    final accent = s.settings.accent;
    return switch (step.kind) {
      QuizKind.meaning => Column(
        children: [
          Text(
            word?.word ?? id,
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            '/${word?.ipa ?? ''}/',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      QuizKind.listen => Center(
        child: _AudioButtons(
          key: ValueKey('audio-$id-listen'),
          urls: {
            if (MediaFlag.has(media, MediaFlag.uk))
              'uk': source.audioUrl(id, 'uk', media),
            if (MediaFlag.has(media, MediaFlag.us))
              'us': source.audioUrl(id, 'us', media),
          },
          autoplayKind: s.settings.autoplay
              ? (MediaFlag.has(
                      media,
                      accent == Accent.us ? MediaFlag.us : MediaFlag.uk,
                    )
                    ? accent
                    : (MediaFlag.has(media, MediaFlag.uk)
                          ? 'uk'
                          : (MediaFlag.has(media, MediaFlag.us) ? 'us' : null)))
              : null,
        ),
      ),
      QuizKind.picture => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Consumer(
          builder: (context, ref, _) => CachedNetworkImage(
            // 题图风格与图鉴/词卡统一跟随 AppSettings.illus。
            imageUrl: ref.watch(illusImageUrlProvider((id: id, thumb: false))),
            height: 180,
            fit: BoxFit.cover,
            errorWidget: (_, __, ___) => const SizedBox(height: 180),
          ),
        ),
      ),
      QuizKind.spell => Column(
        children: [
          Text(
            word?.zh ?? id,
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Center(
            child: _AudioButtons(
              key: ValueKey('audio-$id-spell'),
              urls: {
                if (MediaFlag.has(media, MediaFlag.uk))
                  'uk': source.audioUrl(id, 'uk', media),
                if (MediaFlag.has(media, MediaFlag.us))
                  'us': source.audioUrl(id, 'us', media),
              },
              autoplayKind: s.settings.autoplay
                  ? (MediaFlag.has(
                          media,
                          accent == Accent.us ? MediaFlag.us : MediaFlag.uk,
                        )
                        ? accent
                        : (MediaFlag.has(media, MediaFlag.uk)
                              ? 'uk'
                              : (MediaFlag.has(media, MediaFlag.us)
                                    ? 'us'
                                    : null)))
                  : null,
            ),
          ),
        ],
      ),
    };
  }

  // -------------------------------------------------------------------------
  // 完成页
  // -------------------------------------------------------------------------

  Widget _done(BuildContext context, LearnState s, Translations t) {
    final stats = s.stats;
    final ids = sessionStarIds(
      newIds: s.session.newIds,
      graded: s.session.graded,
    );
    return Center(
      child: SingleChildScrollView(
        child: ContentWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome,
                size: 64,
                color: AppPalette.of(context).accentText,
              ),
              const SizedBox(height: 16),
              Text(
                t.today.empty,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                '${t.practice.accuracy} ${stats.accuracy}% · ${stats.correct}/${stats.total}',
              ),
              if (s.session.progressExempt) ...[
                const SizedBox(height: 4),
                Text(
                  // practice 语义：错词重练不计入复习进度（与 Reading 口径一致）。
                  t.practice.exemptNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 20),
              SessionGlowCard(
                ids: ids,
                onOpenGalaxy: () =>
                    context.router.replacePath('/atlas?view=galaxy'),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => context.router.pop(),
                child: Text(t.common.confirm),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 发音按钮（复用 audioUrl 端口构造 URL，支持自动播放）
// -----------------------------------------------------------------------------

class _AudioButtons extends StatefulWidget {
  const _AudioButtons({super.key, required this.urls, this.autoplayKind});

  /// kind → url，null 表示该口音不可用。
  final Map<String, String?> urls;
  final String? autoplayKind;

  @override
  State<_AudioButtons> createState() => _AudioButtonsState();
}

class _AudioButtonsState extends State<_AudioButtons> {
  final AudioPlayer _player = AudioPlayer();
  String? _playing;

  @override
  void initState() {
    super.initState();
    _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed && mounted) {
        setState(() => _playing = null);
      }
    });
    final auto = widget.autoplayKind;
    if (auto != null && widget.urls[auto] != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _play(auto));
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _play(String kind) async {
    final url = widget.urls[kind];
    if (url == null) return;
    setState(() => _playing = kind);
    try {
      await _player.setUrl(url);
      await _player.play();
    } catch (_) {
      if (mounted) setState(() => _playing = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.urls.entries
        .where((e) => e.value != null)
        .toList();
    if (available.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      children: [
        for (final e in available)
          OutlinedButton.icon(
            onPressed: () => _play(e.key),
            icon: Icon(
              _playing == e.key ? Icons.stop : Icons.volume_up,
              size: 16,
            ),
            label: Text(switch (e.key) {
              'uk' => 'UK',
              'us' => 'US',
              'ex' => 'EX',
              _ => 'EX2',
            }),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              side: BorderSide(
                color: _playing == e.key
                    ? AppPalette.of(context).accentText
                    : AppPalette.of(context).border,
              ),
            ),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// 拼写输入
// -----------------------------------------------------------------------------

class _SpellInput extends StatefulWidget {
  const _SpellInput({super.key, required this.enabled, required this.onSubmit});

  final bool enabled;
  final ValueChanged<String> onSubmit;

  @override
  State<_SpellInput> createState() => _SpellInputState();
}

class _SpellInputState extends State<_SpellInput> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    widget.onSubmit(text);
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            focusNode: _focus,
            enabled: widget.enabled,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: Translations.of(context).quiz.typeEnglish,
            ),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: widget.enabled ? _submit : null,
          child: Text(Translations.of(context).quiz.check),
        ),
      ],
    );
  }
}
