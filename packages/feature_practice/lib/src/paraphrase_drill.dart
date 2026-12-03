import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'specialty_controller.dart';
import 'specialty_logic.dart';
import 'specialty_sheet.dart';

/// 同义替换专项入口：关卡地图 → 逐题作答 → 结果 → 错题重练 / 下一关。
void showParaphraseDrill(BuildContext context) {
  showSpecialtySheet(
    context,
    title: Translations.of(context).practice.paraphraseTitle,
    child: const ParaphraseDrill(),
  );
}

enum _ParaView { map, run, result }

class ParaphraseDrill extends ConsumerStatefulWidget {
  const ParaphraseDrill({super.key});

  @override
  ConsumerState<ParaphraseDrill> createState() => _ParaphraseDrillState();
}

class _ParaphraseDrillState extends ConsumerState<ParaphraseDrill> {
  _ParaView _view = _ParaView.map;
  int _levelIndex = 0;
  ParaphraseRun? _run;

  /// 最后一题结算中：防止重复点击把同一次作答累加两轮。
  bool _saving = false;

  List<ParaphraseLevel> _usable(List<ParaphraseLevel> levels) =>
      levels.where((level) => level.questions.isNotEmpty).toList();

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(paraphraseLevelsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => _empty(t),
      data: (levels) {
        final usable = _usable(levels);
        if (_view != _ParaView.map) {
          final level = _levelIndex < usable.length ? usable[_levelIndex] : null;
          if (level == null || _run == null) return _empty(t);
          return _view == _ParaView.run
              ? _runView(t, level)
              : _resultView(t, usable, level);
        }
        if (usable.isEmpty) return _empty(t);
        return _mapView(t, usable);
      },
    );
  }

  Widget _empty(Translations t) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.swap_horiz_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(
                t.practice.paraphraseNoData,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      );

  Widget _stars(int count, {double size = 22}) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Icon(
              i < count ? Icons.star : Icons.star_border,
              size: size,
              color: i < count ? AppColors.goldDeep : AppColors.muted,
            ),
        ],
      );

  Widget _mapView(Translations t, List<ParaphraseLevel> levels) {
    final drills = ref.read(progressStoreProvider).progress.drills;
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: levels.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.practice.paraphraseLevelMap,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  t.practice.paraphraseNote,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }
        final level = levels[i - 1];
        final record = drills[paraphraseDrillKey(level.word)];
        final stars = paraphraseLevelStars(record);
        return Card(
          child: ListTile(
            leading: _stars(stars),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    level.word,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (level.cefr.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      level.cefr,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.practice.paraphraseStars.replaceAll('{n}', '$stars'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(value: stars / 3),
                ],
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openLevel(i - 1, level),
          ),
        );
      },
    );
  }

  void _openLevel(int index, ParaphraseLevel level) {
    setState(() {
      _levelIndex = index;
      _run = ParaphraseRun(questions: level.questions);
      _view = _ParaView.run;
      _saving = false;
    });
  }

  void _backToMap() {
    setState(() {
      _view = _ParaView.map;
      _run = null;
    });
  }

  Widget _runView(Translations t, ParaphraseLevel level) {
    final run = _run!;
    final question = run.current;
    if (question == null) return _empty(t);
    final options = run.optionsOf(question);
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: t.practice.paraphraseExit,
              onPressed: _backToMap,
              icon: const Icon(Icons.arrow_back),
            ),
            Text(
              t.practice.paraphraseProgress
                  .replaceAll('{current}', '${run.index + 1}')
                  .replaceAll('{total}', '${run.total}'),
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.practice.paraphraseOriginal,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  question.source,
                  style: theme.textTheme.titleMedium,
                ),
                if (run.checked) ...[
                  const SizedBox(height: 14),
                  Text(
                    '${t.practice.paraphraseParaphrase}：'
                    '${question.paraphrase.isNotEmpty ? question.paraphrase : question.key}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                  if (question.note.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      question.note,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        ...options.asMap().entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: run.checked
                        ? (entry.key == paraphraseCorrectIndex(question)
                              ? theme.colorScheme.primaryContainer
                              : theme.colorScheme.errorContainer)
                        : null,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  onPressed: run.checked
                      ? null
                      : () => setState(() => _run = run.select(entry.key)),
                  child: Row(
                    children: [
                      Text(
                        '${entry.key + 1}. ${entry.value}',
                        style: theme.textTheme.bodyLarge,
                      ),
                      if (run.currentSelection == entry.key) ...[
                        const Spacer(),
                        Icon(
                          Icons.radio_button_checked,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        const SizedBox(height: 8),
        if (!run.checked)
          FilledButton.icon(
            onPressed: run.currentSelection == null
                ? null
                : () => setState(() => _run = run.check()),
            icon: const Icon(Icons.check),
            label: Text(t.practice.paraphraseCheck),
          )
        else
          FilledButton.icon(
            onPressed: _saving ? null : () => _advance(level),
            icon: const Icon(Icons.arrow_forward),
            label: Text(
              run.index + 1 >= run.total
                  ? t.practice.paraphraseResult
                  : t.quiz.next,
            ),
          ),
        const SizedBox(height: 12),
        Text(
          t.practice.paraphraseNote,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _advance(ParaphraseLevel level) async {
    final run = _run!;
    if (run.index + 1 < run.total) {
      setState(() => _run = run.next());
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    await ref.read(specialtyDrillWriterProvider).write(
          paraphraseDrillKey(level.word),
          correct: run.correctCount,
          total: run.total,
        );
    if (!mounted) return;
    setState(() {
      _saving = false;
      // 结算期间若用户已返回地图 / 关闭弹层，不强行切到结果页。
      if (_view == _ParaView.run && identical(_run, run)) {
        _view = _ParaView.result;
      }
    });
  }

  Widget _resultView(
    Translations t,
    List<ParaphraseLevel> levels,
    ParaphraseLevel level,
  ) {
    final run = _run!;
    final stars = run.stars;
    final hasNext = _levelIndex + 1 < levels.length;
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: t.practice.paraphraseLevelMap,
              onPressed: _backToMap,
              icon: const Icon(Icons.arrow_back),
            ),
            Text(
              t.practice.paraphraseResult,
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Center(child: _stars(stars, size: 40)),
        const SizedBox(height: 10),
        Center(
          child: Text(
            t.practice.paraphraseStars.replaceAll('{n}', '$stars'),
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            '${t.practice.correct} ${run.correctCount}/${run.total}',
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 24),
        if (run.wrongIndices.isNotEmpty)
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _run = ParaphraseRun.onlyWrong(run);
              _view = _ParaView.run;
            }),
            icon: const Icon(Icons.replay),
            label: Text(
              t.practice.paraphraseRetryWrong
                  .replaceAll('{n}', '${run.wrongIndices.length}'),
            ),
          ),
        if (hasNext) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _openLevel(_levelIndex + 1, levels[_levelIndex + 1]),
            icon: const Icon(Icons.arrow_forward),
            label: Text(t.practice.paraphraseNext),
          ),
        ],
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _backToMap,
          icon: const Icon(Icons.list),
          label: Text(t.practice.paraphraseExit),
        ),
        const SizedBox(height: 16),
        Text(
          t.practice.paraphraseNote,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
