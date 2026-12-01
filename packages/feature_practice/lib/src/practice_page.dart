import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'practice_controller.dart';

@RoutePage()
class PracticePage extends ConsumerStatefulWidget {
  const PracticePage({super.key});

  @override
  ConsumerState<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends ConsumerState<PracticePage> {
  PracticeMode _mode = PracticeMode.word;
  DateTime _started = DateTime.now();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _switch(PracticeMode mode) {
    setState(() {
      _mode = mode;
      _started = DateTime.now();
      _controller.clear();
    });
    ref.invalidate(practiceControllerProvider(mode.name));
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(practiceControllerProvider(_mode.name));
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
                const SizedBox(height: 32),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: SelectableText(
                      s.text,
                      style: Theme.of(context).textTheme.headlineMedium,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _controller,
                  maxLines: 3,
                  autofocus: true,
                  onChanged: (v) => ref.read(practiceControllerProvider(_mode.name).notifier).input(v),
                  decoration: InputDecoration(hintText: t.practice.start),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${t.practice.accuracy}: ${(s.accuracy * 100).round()}%'),
                    Text('${t.practice.wpm}: ${s.finishedAt != null ? _wpm(s) : '--'}'),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => ref.read(practiceControllerProvider(_mode.name).notifier).finish(_started),
                  icon: const Icon(Icons.check),
                  label: Text(t.quiz.check),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _wpm(PracticeState s) {
    final minutes = s.finishedAt!.difference(_started).inSeconds / 60.0;
    if (minutes <= 0) return '--';
    return ((s.correctChars / 5) / minutes).toStringAsFixed(0);
  }
}
