import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';
import 'word_detail_sheet.dart';

@RoutePage()
class AtlasPage extends ConsumerStatefulWidget {
  const AtlasPage({super.key});

  @override
  ConsumerState<AtlasPage> createState() => _AtlasPageState();
}

class _AtlasPageState extends ConsumerState<AtlasPage> {
  final _search = TextEditingController();
  Set<String> _bookmarks = const <String>{};

  @override
  void initState() {
    super.initState();
    _bookmarks = ref.read(progressStoreProvider).progress.bookmarks.toSet();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _toggleBookmark(String id) async {
    final store = ref.read(progressStoreProvider);
    final next = _bookmarks.toSet();
    if (!next.remove(id)) next.add(id);
    setState(() => _bookmarks = next);
    await store.saveProgress(
      store.progress.copyWith(bookmarks: next.toList(growable: false)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(atlasControllerProvider);
    final progress = ref.watch(progressStreamProvider).value ?? const Progress();
    final scheduler = ref.watch(fsrsSchedulerProvider);

    return Scaffold(
      appBar: AppBar(title: Text(t.atlas.title), centerTitle: false),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('${t.common.loading} · $e')),
        data: (s) => ContentWidth(
          maxWidth: 1400,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    hintText: t.common.search,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: ref.read(atlasControllerProvider.notifier).setQuery,
                ),
              ),
              _filters(s, t),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    t.atlas.count.replaceAll('{n}', '${s.filtered.length}'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              Expanded(
                child: s.filtered.isEmpty
                    ? Center(child: Text(t.atlas.noResult))
                    : LayoutBuilder(
                        builder: (context, constraints) =>
                            _list(context, constraints, s, t, progress, scheduler),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters(AtlasState s, Translations t) {
    final notifier = ref.read(atlasControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: DropdownButton<String?>(
              value: s.level,
              isExpanded: true,
              hint: Text(t.atlas.filterByLevel),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(t.common.all)),
                ...s.info.cefr.map(
                  (l) => DropdownMenuItem<String?>(value: l, child: Text(l)),
                ),
              ],
              onChanged: notifier.setLevel,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButton<String?>(
              value: s.topic,
              isExpanded: true,
              hint: Text(t.atlas.filterByTopic),
              items: [
                DropdownMenuItem<String?>(value: null, child: Text(t.common.all)),
                ...s.info.topics.map(
                  (topic) => DropdownMenuItem<String?>(
                    value: topic[0],
                    child: Text(topic[1], overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: notifier.setTopic,
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(
    BuildContext context,
    BoxConstraints constraints,
    AtlasState s,
    Translations t,
    Progress progress,
    FsrsScheduler scheduler,
  ) {
    Widget item(WordRef ref) {
      final bookmarked = _bookmarks.contains(ref.id);
      return Row(
        children: [
          Expanded(
            child: WordTile(
              ref: ref,
              levelLabel: s.info.cefr[ref.cefr],
              topicLabel: s.info.topics[ref.topic][1],
              isMastered: scheduler.isMastered(progress.cards[ref.id]),
              onTap: () => showWordDetail(context, ref.id),
            ),
          ),
          IconButton(
            icon: Icon(
              bookmarked ? Icons.star : Icons.star_border,
              color: bookmarked ? AppColors.gold : AppColors.muted,
            ),
            onPressed: () => _toggleBookmark(ref.id),
          ),
        ],
      );
    }

    if (constraints.maxWidth >= Breakpoints.compact) {
      final columns = constraints.maxWidth >= 1100 ? 3 : 2;
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisExtent: 92,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
        ),
        itemCount: s.filtered.length,
        itemBuilder: (context, i) => item(s.filtered[i]),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: s.filtered.length,
      itemBuilder: (context, i) => item(s.filtered[i]),
    );
  }
}
