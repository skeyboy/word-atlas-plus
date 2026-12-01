import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_galaxy/feature_galaxy.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';
import 'word_detail_sheet.dart';

/// 图鉴三视图；持久化值对应 [AppSettings.view]。
enum AtlasView { grid, list, galaxy }

AtlasView atlasViewFrom(String value) => AtlasView.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AtlasView.grid,
    );

@RoutePage()
class AtlasPage extends ConsumerStatefulWidget {
  const AtlasPage({super.key});

  @override
  ConsumerState<AtlasPage> createState() => _AtlasPageState();
}

class _AtlasPageState extends ConsumerState<AtlasPage> {
  final _search = TextEditingController();
  Set<String> _bookmarks = const <String>{};
  late AtlasView _view;

  /// 深链 ?level= 只应用一次，避免覆盖用户后续的手动筛选。
  bool _levelApplied = false;

  @override
  void initState() {
    super.initState();
    final store = ref.read(progressStoreProvider);
    _bookmarks = store.progress.bookmarks.toSet();
    // 深链 ?view= 仅本次会话覆盖持久化值，不写回 AppSettings。
    final deepLinkView = context.routeData.queryParams.optString('view');
    if (deepLinkView != null &&
        AtlasView.values.any((e) => e.name == deepLinkView)) {
      _view = atlasViewFrom(deepLinkView);
    } else {
      _view = atlasViewFrom(store.settings.view);
    }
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

  /// 切换视图并立即持久化到 AppSettings.view。
  Future<void> _setView(Set<AtlasView> selection) async {
    if (selection.isEmpty) return;
    final next = selection.first;
    if (next == _view) return;
    setState(() => _view = next);
    final store = ref.read(progressStoreProvider);
    await store.saveSettings(store.settings.copyWith(view: next.name));
  }

  /// 深链 ?level= 与 ?view= 一致：仅本次会话覆盖筛选，不写回 AppSettings。
  /// 需等数据就绪后应用，且放在 post-frame 里避免 build 期间改 state。
  void _applyDeepLinkLevel(AtlasState s) {
    if (_levelApplied) return;
    _levelApplied = true;
    final label = context.routeData.queryParams.optString('level');
    if (label == null || !s.info.cefr.contains(label) || s.level == label) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(atlasControllerProvider.notifier).setLevel(label);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    final async = ref.watch(atlasControllerProvider);
    final progress = ref.watch(progressStreamProvider).value ?? const Progress();
    final scheduler = ref.watch(fsrsSchedulerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.atlas.title),
        centerTitle: false,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: SegmentedButton<AtlasView>(
              segments: [
                ButtonSegment<AtlasView>(
                  value: AtlasView.grid,
                  icon: const Icon(Icons.grid_view, size: 18),
                  label: Text(t.atlas.viewGrid),
                ),
                ButtonSegment<AtlasView>(
                  value: AtlasView.list,
                  icon: const Icon(Icons.view_list, size: 18),
                  label: Text(t.atlas.viewList),
                ),
                ButtonSegment<AtlasView>(
                  value: AtlasView.galaxy,
                  icon: const Icon(Icons.auto_awesome, size: 18),
                  label: Text(t.atlas.viewGalaxy),
                ),
              ],
              selected: {_view},
              onSelectionChanged: _setView,
              showSelectedIcon: false,
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('${t.common.loading} · $e')),
        data: (s) {
          _applyDeepLinkLevel(s);
          return ContentWidth(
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
                  child: switch (_view) {
                    AtlasView.galaxy => GalaxyView(
                        focusIds: _focusIds(s),
                        onWordTap: (id) => showWordDetail(context, id),
                        onStartLearning: null,
                        showStats: false,
                      ),
                    _ => s.filtered.isEmpty
                        ? Center(child: Text(t.atlas.noResult))
                        : LayoutBuilder(
                            builder: (context, constraints) =>
                                _list(context, constraints, s, t, progress, scheduler),
                          ),
                  },
                ),
              ],
            ),
          );
        },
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

  /// 仅在有搜索词或筛选时高亮命中词；无筛选时不画满屏金环。
  Set<String> _focusIds(AtlasState s) {
    final hasFilter =
        s.query.trim().isNotEmpty || s.level != null || s.topic != null;
    return hasFilter ? s.filtered.map((r) => r.id).toSet() : <String>{};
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

    // list 视图强制单列；grid 视图沿用宽屏多列（窄屏回落单列）。
    if (_view == AtlasView.list || constraints.maxWidth < Breakpoints.compact) {
      return ListView.builder(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        itemCount: s.filtered.length,
        itemBuilder: (context, i) => item(s.filtered[i]),
      );
    }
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
}
