import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_atlas/feature_atlas.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'specialty_controller.dart';
import 'specialty_logic.dart';
import 'specialty_sheet.dart';

/// 易混词专项入口：组列表（搜索 / 状态 / CEFR 筛选）→ 组详情 → 3 题小测 → 结果。
void showConfusableDrill(BuildContext context) {
  showSpecialtySheet(
    context,
    title: Translations.of(context).practice.confusableGroups,
    child: const ConfusableDrill(),
  );
}

enum _ConfView { list, detail, quiz, result }

const List<String> _cefrLabels = <String>['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

class ConfusableDrill extends ConsumerStatefulWidget {
  const ConfusableDrill({super.key});

  @override
  ConsumerState<ConfusableDrill> createState() => _ConfusableDrillState();
}

class _ConfusableDrillState extends ConsumerState<ConfusableDrill> {
  _ConfView _view = _ConfView.list;
  String _query = '';
  ConfusableStatusFilter _status = ConfusableStatusFilter.all;
  final Set<int> _cefrLevels = <int>{};
  ConfusableGroup? _group;
  ConfusableQuizRun? _run;
  bool _passed = false;

  /// 最后一题结算中：防止重复点击把同一次作答累加两轮。
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(confusableGroupsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => _noMatch(t),
      data: (groups) {
        if (_view == _ConfView.list) return _listView(t, groups);
        final group = _group;
        if (group == null) return _noMatch(t);
        return switch (_view) {
          _ConfView.detail => _detailView(t, group),
          _ConfView.quiz => _run == null ? _noMatch(t) : _quizView(t),
          _ConfView.result => _resultView(t, groups, group),
          _ConfView.list => _listView(t, groups),
        };
      },
    );
  }

  Widget _noMatch(Translations t) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.compare_arrows_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 12),
              Text(
                t.practice.confusableNoMatch,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      );

  Widget _listView(Translations t, List<ConfusableGroup> groups) {
    final drills = ref.read(progressStoreProvider).progress.drills;
    final filtered = searchConfusableGroups(
      groups,
      query: _query,
      drills: drills,
      status: _status,
      cefrLevels: _cefrLevels,
    );
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            // 搜索同时匹配英文词与中文释义，不限制字符集；关闭自动更正与
            // 联想，且不自动获焦，由用户点击决定输入时机。
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: t.practice.confusableSearchHint,
              prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SegmentedButton<ConfusableStatusFilter>(
            segments: [
              ButtonSegment(
                value: ConfusableStatusFilter.all,
                label: Text(t.practice.confusableFilterAll),
              ),
              ButtonSegment(
                value: ConfusableStatusFilter.passed,
                label: Text(t.practice.confusableFilterPassed),
              ),
              ButtonSegment(
                value: ConfusableStatusFilter.pending,
                label: Text(t.practice.confusableFilterUnpassed),
              ),
            ],
            selected: {_status},
            onSelectionChanged: (value) =>
                setState(() => _status = value.first),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                t.practice.confusableFilterDifficulty,
                style: theme.textTheme.bodySmall,
              ),
              for (var i = 0; i < _cefrLabels.length; i++)
                FilterChip(
                  label: Text(_cefrLabels[i]),
                  selected: _cefrLevels.contains(i),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _cefrLevels.add(i);
                    } else {
                      _cefrLevels.remove(i);
                    }
                  }),
                ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? _noMatch(t)
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final group = filtered[i];
                    final passed = confusableGroupPassed(drills, group.id);
                    return Card(
                      child: ListTile(
                        title: Text(
                          group.words.map((w) => w.word).join(' / '),
                          style: theme.textTheme.titleMedium,
                        ),
                        subtitle: Text(
                          [
                            if (group.cefr.isNotEmpty) group.cefr,
                            ...group.words.map((w) => w.zh).where(
                                  (zh) => zh.isNotEmpty,
                                ),
                          ].join(' · '),
                        ),
                        trailing: passed
                            ? Icon(
                                Icons.check_circle,
                                color: theme.colorScheme.primary,
                              )
                            : const Icon(Icons.chevron_right),
                        onTap: () => setState(() {
                          _group = group;
                          _view = _ConfView.detail;
                        }),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _detailView(Translations t, ConfusableGroup group) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: t.practice.confusableGroups,
              onPressed: () => setState(() => _view = _ConfView.list),
              icon: const Icon(Icons.arrow_back),
            ),
            Expanded(
              child: Text(
                group.words.map((w) => w.word).join(' / '),
                style: theme.textTheme.titleLarge,
              ),
            ),
            if (group.cefr.isNotEmpty)
              Chip(
                label: Text(group.cefr),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        if (group.core.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(group.core, style: theme.textTheme.bodyMedium),
        ],
        if (group.points.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            t.quiz.hint,
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 6),
          ...group.points.map(
            (point) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• '),
                  Expanded(child: Text(point)),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Text(
          t.practice.confusableViewCard,
          style: theme.textTheme.labelLarge,
        ),
        const SizedBox(height: 6),
        ...group.words.map(
          (word) => ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: Text(
              word.word,
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            subtitle: Text(
              [word.pos, word.zh].where((s) => s.isNotEmpty).join(' · '),
            ),
            trailing: const Icon(Icons.open_in_new, size: 16),
            onTap: () => showWordLookup(
              context,
              word.id.isEmpty ? word.word : word.id,
              word: word.word,
            ),
          ),
        ),
        if (group.examples.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...group.examples.map(
            (example) => Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(example.en),
                    if (example.zh.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        example.zh,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: group.quizzes.isEmpty
              ? null
              : () => setState(() {
                  _run = ConfusableQuizRun(questions: group.quizzes);
                  _view = _ConfView.quiz;
                  _saving = false;
                }),
          icon: const Icon(Icons.quiz_outlined),
          label: Text(t.practice.confusableQuiz),
        ),
      ],
    );
  }

  Widget _quizView(Translations t) {
    final run = _run!;
    final quiz = run.current;
    if (quiz == null) return _noMatch(t);
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: t.practice.confusableQuiz,
              onPressed: () => setState(() => _view = _ConfView.detail),
              icon: const Icon(Icons.arrow_back),
            ),
            Text(
              '${t.practice.confusableQuiz} ${run.index + 1}/${run.total}',
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: SelectableText(
              quiz.prompt,
              style: theme.textTheme.titleMedium,
            ),
          ),
        ),
        const SizedBox(height: 14),
        ...quiz.options.asMap().entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: run.checked
                        ? (run.isCorrectAt(entry.key)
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
        if (run.checked && quiz.explanation.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(quiz.explanation, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: 12),
        if (!run.checked)
          FilledButton.icon(
            onPressed: run.currentSelection == null
                ? null
                : () => setState(() => _run = run.check()),
            icon: const Icon(Icons.check),
            label: Text(t.quiz.check),
          )
        else
          FilledButton.icon(
            onPressed: _saving ? null : _advance,
            icon: const Icon(Icons.arrow_forward),
            label: Text(
              run.index + 1 >= run.total
                  ? t.common.done
                  : t.quiz.next,
            ),
          ),
      ],
    );
  }

  Future<void> _advance() async {
    final run = _run!;
    if (run.index + 1 < run.total) {
      setState(() => _run = run.next());
      return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    final group = _group!;
    final record = await ref.read(specialtyDrillWriterProvider).write(
          confusableDrillKey(group.id),
          correct: run.correctCount,
          total: run.total,
        );
    if (!mounted) return;
    final passed = record != null
        ? confusablePassed(record)
        : confusableGroupPassed(
            ref.read(progressStoreProvider).progress.drills,
            group.id,
          );
    setState(() {
      _saving = false;
      // 结算期间若用户已返回详情 / 关闭弹层，不强行切到结果页。
      if (_view == _ConfView.quiz && identical(_run, run)) {
        _passed = passed;
        _view = _ConfView.result;
      }
    });
  }

  Widget _resultView(
    Translations t,
    List<ConfusableGroup> groups,
    ConfusableGroup group,
  ) {
    final run = _run!;
    final theme = Theme.of(context);
    final currentIndex = groups.indexWhere((g) => g.id == group.id);
    final hasNext = currentIndex >= 0 && currentIndex + 1 < groups.length;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: t.practice.confusableQuiz,
              onPressed: () => setState(() => _view = _ConfView.detail),
              icon: const Icon(Icons.arrow_back),
            ),
            Text(
              t.practice.confusableQuiz,
              style: theme.textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Center(
          child: Icon(
            _passed ? Icons.check_circle : Icons.info_outline,
            size: 48,
            color: _passed ? theme.colorScheme.primary : theme.colorScheme.error,
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Text(
            _passed
                ? t.practice.confusableQuizPassed
                : t.practice.confusableQuizFailed,
            textAlign: TextAlign.center,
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
        if (!_passed && run.total > 0)
          OutlinedButton.icon(
            onPressed: () => setState(() {
              // 全部答对但累计答对数未达通过线时没有错题可练，
              // 此时整组重做，避免进入 0 题的空白状态。
              _run = run.wrongIndices.isEmpty
                  ? ConfusableQuizRun(questions: run.questions)
                  : ConfusableQuizRun.onlyWrong(run);
              _view = _ConfView.quiz;
              _saving = false;
            }),
            icon: const Icon(Icons.replay),
            label: Text(t.practice.again),
          ),
        if (_passed && hasNext) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => setState(() {
              _group = groups[currentIndex + 1];
              _run = null;
              _view = _ConfView.detail;
              _saving = false;
            }),
            icon: const Icon(Icons.arrow_forward),
            label: Text(t.practice.confusableNextGroup),
          ),
        ],
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.done),
          label: Text(t.common.done),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => setState(() {
            _view = _ConfView.list;
            _group = null;
            _run = null;
          }),
          icon: const Icon(Icons.list),
          label: Text(t.practice.confusableGroups),
        ),
      ],
    );
  }
}
