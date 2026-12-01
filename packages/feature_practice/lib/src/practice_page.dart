import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'practice_controller.dart';
import 'practice_selection.dart';

@RoutePage()
class PracticePage extends ConsumerStatefulWidget {
  const PracticePage({super.key});

  @override
  ConsumerState<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends ConsumerState<PracticePage> {
  PracticeMode _mode = PracticeMode.word;
  late PracticeScope _scope;
  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _ticker;

  /// 模式与选词范围一起作为 provider 参数，切换任一都会重建练习。
  String get _providerKey => practiceKey(_mode, _scope);

  @override
  void initState() {
    super.initState();
    // 线上默认：有学习记录时 recent，否则 path。
    _scope = defaultPracticeScope(ref.read(progressStoreProvider).progress);
    // 每秒刷新一次实时用时 / WPM。
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = ref.read(practiceControllerProvider(_providerKey)).value;
      if (mounted && s != null && !s.finished) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _switch(PracticeMode mode) {
    setState(() {
      _mode = mode;
      _textController.clear();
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

  String _scopeLabel(PracticeScope scope) => switch (scope) {
        PracticeScope.recent => t.practice.scopeRecent,
        PracticeScope.mistakes => t.practice.scopeMistakes,
        PracticeScope.saved => t.practice.scopeSaved,
        PracticeScope.path => t.practice.scopePath,
      };

  void _submit(PracticeController notifier) {
    notifier.submit();
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final provider = practiceControllerProvider(_providerKey);
    final async = ref.watch(provider);
    final notCountedNote = t.practice.notCounted;

    // 换题后同步输入框并保持焦点。
    ref.listen(provider.select((a) => a.value?.index), (prev, next) {
      if (prev != next) {
        _textController.text = ref.read(provider).value?.currentInput ?? '';
        _focusNode.requestFocus();
      }
    });

    return Scaffold(
      appBar: AppBar(title: Text(t.practice.title)),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (s) => ContentWidth(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<PracticeMode>(
                  segments: [
                    ButtonSegment(value: PracticeMode.word, label: Text(t.practice.word)),
                    ButtonSegment(value: PracticeMode.sentence, label: Text(t.practice.sentence)),
                    ButtonSegment(value: PracticeMode.dictation, label: Text(t.practice.dictation)),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (v) => _switch(v.first),
                ),
                const SizedBox(height: 12),
                Text(
                  notCountedNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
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
                  _summary(context, t, s)
                else ...[
                  _questionCard(context, s),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _textController,
                    focusNode: _focusNode,
                    maxLines: s.mode == PracticeMode.sentence ? 3 : 1,
                    autofocus: true,
                    enabled: s.current != null,
                    onChanged: (v) {
                      final notifier = ref.read(provider.notifier);
                      notifier.input(v);
                      // 单词/听写模式：输入完全匹配时自动进入下一题。
                      final target = s.current?.target ?? '';
                      if (s.mode != PracticeMode.sentence &&
                          target.isNotEmpty &&
                          v.trim().toLowerCase() == target.toLowerCase()) {
                        _submit(notifier);
                      }
                    },
                    onSubmitted: (_) => _submit(ref.read(provider.notifier)),
                    decoration: InputDecoration(
                      hintText: s.mode == PracticeMode.sentence
                          ? t.practice.start
                          : '${t.practice.start}（${t.quiz.hint}: ${_hintOf(s)}）',
                    ),
                  ),
                  const SizedBox(height: 12),
                  _statsRow(t, s),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => _submit(ref.read(provider.notifier)),
                    icon: const Icon(Icons.check),
                    label: Text(s.index + 1 >= s.items.length ? t.common.confirm : t.quiz.next),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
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
        Text('第 $current/$total 题'),
        const SizedBox(width: 12),
        Expanded(
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : (s.finished ? 1 : s.index / total),
          ),
        ),
      ],
    );
  }

  Widget _questionCard(BuildContext context, PracticeState s) {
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
              if (s.mode == PracticeMode.dictation) _dictationAudio(item),
              const SizedBox(height: 8),
              Text(
                item.zh,
                style: Theme.of(context).textTheme.titleMedium,
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dictationAudio(PracticeItem item) {
    final source = ref.read(atlasSourceProvider);
    final entry = WordEntry(
      id: item.id,
      w: item.word,
      uk: '',
      us: '',
      senses: const [],
      ex: const [],
      m: item.media,
    );
    return AudioBar(
      entry: entry,
      audioUrl: (kind) => switch (kind) {
        'uk' when MediaFlag.has(item.media, MediaFlag.uk) =>
          source.audioUrl(item.id, 'uk', item.media),
        'us' when MediaFlag.has(item.media, MediaFlag.us) =>
          source.audioUrl(item.id, 'us', item.media),
        _ => null,
      },
    );
  }

  Widget _statsRow(Translations t, PracticeState s) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text('${t.practice.wpm}: ${s.wpm.toStringAsFixed(0)}'),
        Text('${t.practice.accuracy}: ${(s.accuracy * 100).round()}%'),
        Text('用时: ${(s.totalElapsedMs / 1000).round()}s'),
      ],
    );
  }

  Widget _summary(BuildContext context, Translations t, PracticeState s) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text('练习完成', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                StatCard(value: s.wpm.toStringAsFixed(0), label: t.practice.wpm),
                StatCard(
                  value: '${(s.accuracy * 100).round()}%',
                  label: t.practice.accuracy,
                ),
                StatCard(value: '${(s.elapsedMs / 1000).round()}s', label: '用时'),
              ],
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => ref.invalidate(practiceControllerProvider(_providerKey)),
              icon: const Icon(Icons.refresh),
              label: const Text('再来一轮'),
            ),
          ],
        ),
      ),
    );
  }
}
