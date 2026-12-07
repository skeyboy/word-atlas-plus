import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_core/core.dart';
import 'package:word_atlas_feature_galaxy/feature_galaxy.dart';
import 'package:word_atlas_localization/localization.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'atlas_controller.dart';
import 'atlas_nav.dart';
import 'atlas_deeplink.dart';
import 'atlas_word_tile.dart';
import 'word_detail_sheet.dart';
import 'word_morph.dart';

/// 图鉴三视图；持久化值对应 [AppSettings.view]。
enum AtlasView { grid, list, galaxy }

AtlasView atlasViewFrom(String value) => AtlasView.values.firstWhere(
  (e) => e.name == value,
  orElse: () => AtlasView.grid,
);

enum _LoadPhase { loading, error, data }

@RoutePage()
class AtlasPage extends ConsumerStatefulWidget {
  const AtlasPage({super.key});

  @override
  ConsumerState<AtlasPage> createState() => _AtlasPageState();
}

class _AtlasPageState extends ConsumerState<AtlasPage> {
  final _search = TextEditingController();
  late AtlasView _view;

  /// 深链 ?level= 只应用一次，避免覆盖用户后续的手动筛选。
  bool _levelApplied = false;

  /// 深链 ?topic= 同样只应用一次。
  bool _topicApplied = false;

  /// 已消费的跨 tab 跳转请求序号，用于去重。
  int _navSeq = 0;

  /// 数据未就绪时暂存的跨 tab 筛选请求（数据到货后应用）。
  AtlasNavRequest? _pendingNav;

  @override
  void initState() {
    super.initState();
    // 深链 ?view= 仅本次会话覆盖持久化值，不写回 AppSettings。
    final deepLinkView = context.routeData.queryParams.optString('view');
    if (deepLinkView != null &&
        AtlasView.values.any((e) => e.name == deepLinkView)) {
      _view = atlasViewFrom(deepLinkView);
    } else {
      _view = atlasViewFrom(ref.read(progressStoreProvider).settings.view);
    }
    // 页面可能是在请求之后才被首次构建的（懒加载 tab）：补消费最新请求。
    final nav = ref.read(atlasNavRequestProvider);
    if (nav != null) {
      _navSeq = nav.seq;
      final navView = nav.view;
      if (navView != null &&
          AtlasView.values.any((e) => e.name == navView)) {
        _view = atlasViewFrom(navView);
      }
      final current = ref.read(atlasControllerProvider).value;
      if (current == null) {
        _pendingNav = nav;
      } else {
        _applyNavFilters(nav, current);
      }
    }
  }

  /// 应用跨 tab 跳转带来的 topic / level（view 由调用方直接 setState）。
  ///
  /// 与深链一致：只在数据就绪后落一次，不写回 AppSettings；值非法时忽略。
  void _applyNavFilters(AtlasNavRequest req, AtlasState s) {
    final topic = deepLinkTopic(
      topics: s.info.topics,
      key: req.topic,
      current: s.topic,
    );
    final level = req.level;
    final applyLevel =
        level != null && s.info.cefr.contains(level) && s.level != level;
    if (topic == null && !applyLevel) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final controller = ref.read(atlasControllerProvider.notifier);
      if (topic != null) controller.setTopic(topic);
      if (applyLevel) controller.setLevel(level);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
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

  /// 深链 `?topic=`：值必须存在于 `AtlasInfo.topics` 且与当前话题不同才应用，
  /// 只在本次会话生效，不写回 AppSettings；缺少 `?view=` 时不改视图。
  void _applyDeepLinkTopic(AtlasState s) {
    if (_topicApplied) return;
    _topicApplied = true;
    final key = deepLinkTopic(
      topics: s.info.topics,
      key: context.routeData.queryParams.optString('topic'),
      current: s.topic,
    );
    if (key == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(atlasControllerProvider.notifier).setTopic(key);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    // 只 watch 加载阶段：筛选、书签、进度变化不再重建页面骨架与 AppBar。
    final phase = ref.watch(
      atlasControllerProvider.select((a) {
        if (a.hasValue) return _LoadPhase.data;
        if (a.hasError) return _LoadPhase.error;
        return _LoadPhase.loading;
      }),
    );
    // 跨 tab 跳转请求：切 view 立即生效，topic/level 等数据就绪后应用。
    ref.listen(atlasNavRequestProvider, (_, next) {
      if (next == null || next.seq == _navSeq) return;
      _navSeq = next.seq;
      final navView = next.view;
      if (navView != null &&
          AtlasView.values.any((e) => e.name == navView)) {
        final target = atlasViewFrom(navView);
        if (target != _view) setState(() => _view = target);
      }
      final current = ref.read(atlasControllerProvider).value;
      if (current == null) {
        _pendingNav = next;
      } else {
        _applyNavFilters(next, current);
      }
    });
    final errorText = phase == _LoadPhase.error
        ? ref.watch(
            atlasControllerProvider.select(
              (a) => a.hasError ? '${a.error}' : '',
            ),
          )
        : '';
    // 深链 ?level= / ?topic= 在数据就绪后各应用一次（两者可同时生效，取交集）。
    ref.listen(atlasControllerProvider, (_, next) {
      final v = next.value;
      if (v != null) {
        _applyDeepLinkLevel(v);
        _applyDeepLinkTopic(v);
        final pending = _pendingNav;
        if (pending != null) {
          _pendingNav = null;
          _applyNavFilters(pending, v);
        }
      }
    });
    // 命中缓存时状态已是 AsyncData，listen 不会再通知；此时补一次应用。
    if (phase == _LoadPhase.data) {
      final ready = ref.read(atlasControllerProvider).requireValue;
      _applyDeepLinkLevel(ready);
      _applyDeepLinkTopic(ready);
    }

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
      body: switch (phase) {
        _LoadPhase.loading => const Center(child: CircularProgressIndicator()),
        _LoadPhase.error => AtlasErrorView(
          onRetry: () => ref.invalidate(atlasControllerProvider),
          detail: errorText.isEmpty ? null : errorText,
        ),
        _LoadPhase.data => ContentWidth(
          maxWidth: 1400,
          // 主体自身不 watch 图鉴状态，各分区独立订阅（见 _AtlasBody）。
          child: _AtlasBody(view: _view, searchController: _search),
        ),
      },
    );
  }
}

/// 图鉴加载失败视图：图标 + 友好失败文案 + 重试按钮（附技术细节供排查）。
/// 独立公开供页面与回归测试复用，结构参照 feature_reading 的 _StatusView。
class AtlasErrorView extends StatelessWidget {
  const AtlasErrorView({super.key, required this.onRetry, this.detail});

  final VoidCallback onRetry;

  /// 原始异常文本，作为灰色小字补充展示，不与用户文案混排。
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    return Center(
      child: ContentWidth(
        maxWidth: 480,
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
                t.atlas.errorTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t.atlas.errorBody,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: AppPalette.of(context).muted,
                ),
              ),
              if (detail != null && detail!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  detail!,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppPalette.of(context).muted,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(onPressed: onRetry, child: Text(t.common.retry)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 图鉴空结果视图：无命中文案 + 可选「清除筛选」动作。
class AtlasEmptyResult extends StatelessWidget {
  const AtlasEmptyResult({super.key, this.canClearFilters = false, this.onClearFilters});

  /// 当前是否存在搜索词或级别/话题筛选；存在时才显示清除按钮。
  final bool canClearFilters;
  final VoidCallback? onClearFilters;

  @override
  Widget build(BuildContext context) {
    final t = Translations.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.search_off,
            size: 40,
            color: AppPalette.of(context).muted,
          ),
          const SizedBox(height: 12),
          Text(
            t.atlas.noResult,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (canClearFilters && onClearFilters != null) ...[
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: onClearFilters,
              child: Text(t.atlas.clearFilters),
            ),
          ],
        ],
      ),
    );
  }
}

/// 页面主体：搜索框、筛选条、结果计数、滚动区互为独立重建边界。
/// 输入查询词时只有 _ResultCount（计数）与 _ResultArea（滚动区）重建，
/// 筛选条仅在 level/topic 变化时重建。
class _AtlasBody extends StatelessWidget {
  const _AtlasBody({required this.view, required this.searchController});

  final AtlasView view;
  final TextEditingController searchController;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SearchBar(controller: searchController),
        const _FilterBar(),
        const _ResultCount(),
        Expanded(
          child: _ResultArea(view: view, searchController: searchController),
        ),
      ],
    );
  }
}

class _SearchBar extends ConsumerWidget {
  const _SearchBar({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final notifier = ref.read(atlasControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
      child: Semantics(
        textField: true,
        label: t.atlas.searchHint,
        child: TextField(
          controller: controller,
          // 搜索同时支持英文词与中文释义，不过滤字符集；但关闭英文自动
          // 更正与联想，避免输入单词时被输入法改写。不设 autofocus，
          // 焦点完全由用户点击决定。
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: t.common.search,
            prefixIcon: const Icon(Icons.search),
            // 用 ValueListenableBuilder 局部响应输入，不重建整页。
            suffixIcon: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) {
                if (value.text.isEmpty) return const SizedBox.shrink();
                return Semantics(
                  button: true,
                  label: t.atlas.clearSearch,
                  child: IconButton(
                    tooltip: t.atlas.clearSearch,
                    icon: const Icon(Icons.clear),
                    onPressed: () {
                      controller.clear();
                      notifier.setQuery('');
                    },
                  ),
                );
              },
            ),
          ),
          onChanged: notifier.setQuery,
        ),
      ),
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    // select 元组：仅 level/topic 变化时重建；info 实例稳定不触发。
    final (level, topic, info) = ref.watch(
      atlasControllerProvider.select(
        (a) => (a.value?.level, a.value?.topic, a.value?.info),
      ),
    );
    if (info == null) return const SizedBox.shrink();
    final notifier = ref.read(atlasControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(
        children: [
          Expanded(
            // 与全局输入风格（OutlineInputBorder · borderSide.none · 圆角 14）
            // 保持一致：去下划线，改用填充圆角容器承载。
            child: _filterContainer(
              context,
              DropdownButton<String?>(
                value: level,
                isExpanded: true,
                isDense: true,
                hint: Text(t.atlas.filterByLevel),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(t.common.all),
                  ),
                  ...info.cefr.map(
                    (l) => DropdownMenuItem<String?>(value: l, child: Text(l)),
                  ),
                ],
                onChanged: notifier.setLevel,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _filterContainer(
              context,
              DropdownButton<String?>(
                value: topic,
                isExpanded: true,
                isDense: true,
                hint: Text(t.atlas.filterByTopic),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(t.common.all),
                  ),
                  ...info.topics.map(
                    (topic) => DropdownMenuItem<String?>(
                      value: topic[0],
                      child: Text(topic[1], overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ],
                onChanged: notifier.setTopic,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 筛选下拉的统一容器：填充卡片色 + 圆角 14，替代原生下划线样式。
  Widget _filterContainer(BuildContext context, Widget child) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppPalette.of(context).card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: DropdownButtonHideUnderline(child: child),
    );
  }
}

/// 结果计数：视觉沿用 atlas.count；语义用 liveRegion + atlas.resultCount
/// 播报，不重复显示两条。
class _ResultCount extends ConsumerWidget {
  const _ResultCount();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Translations.of(context);
    final n = ref.watch(
      atlasControllerProvider.select((a) => a.value?.filtered.length ?? 0),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Semantics(
          liveRegion: true,
          label: t.atlas.resultCount.replaceAll('{n}', '$n'),
          excludeSemantics: true,
          child: Text(
            t.atlas.count.replaceAll('{n}', '$n'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ),
    );
  }
}

class _ResultArea extends ConsumerWidget {
  const _ResultArea({required this.view, required this.searchController});

  final AtlasView view;
  final TextEditingController searchController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(atlasControllerProvider.select((a) => a.value));
    if (s == null) return const SizedBox.shrink();
    return switch (view) {
      // 星图独占滚动区：条件渲染，网格此时不会构建。
      AtlasView.galaxy => GalaxyView(
        focusIds: _focusIds(s),
        onWordTap: (id) => showWordDetail(context, id),
        onStartLearning: null,
        showStats: false,
      ),
      _ =>
        s.filtered.isEmpty
            ? AtlasEmptyResult(
                canClearFilters:
                    s.query.trim().isNotEmpty ||
                    s.level != null ||
                    s.topic != null,
                onClearFilters: () {
                  searchController.clear();
                  final notifier = ref.read(atlasControllerProvider.notifier);
                  notifier.setQuery('');
                  notifier.setLevel(null);
                  notifier.setTopic(null);
                },
              )
            : LayoutBuilder(
                builder: (context, constraints) =>
                    _scrollable(context, constraints, s),
              ),
    };
  }

  /// 仅在有搜索词或筛选时高亮命中词；无筛选时不画满屏金环。
  Set<String> _focusIds(AtlasState s) {
    final hasFilter =
        s.query.trim().isNotEmpty || s.level != null || s.topic != null;
    return hasFilter ? s.filtered.map((r) => r.id).toSet() : <String>{};
  }

  Widget _scrollable(
    BuildContext context,
    BoxConstraints constraints,
    AtlasState s,
  ) {
    // 过滤签名编入 PageStorageKey：
    // - 视图切换 / 进入星图再返回：key 不变，自动恢复滚动位置；
    // - 筛选变化（查询/级别/话题）：key 变化 → 无存储偏移 → 自然回到顶部。
    // 选用 PageStorageKey 而非手动缓存 offset：由框架在元素销毁/重建时
    // 自动存取，无需管理 ScrollController 生命周期与初始偏移注入。
    final sig = '${s.level ?? ''}|${s.topic ?? ''}|${s.query.trim()}';
    Widget item(WordRef r, {bool morph = false}) => _AtlasWordCard(
      wordRef: r,
      levelLabel: s.info.cefr[r.cefr],
      topicLabel: s.info.topics[r.topic][1],
      morph: morph,
    );

    // list 视图强制单列；grid 视图沿用宽屏多列（窄屏回落单列）。
    if (view == AtlasView.list || constraints.maxWidth < Breakpoints.compact) {
      return ListView.builder(
        key: PageStorageKey('atlas-list-$sig'),
        scrollCacheExtent: ScrollCacheExtent.pixels(400),
        addAutomaticKeepAlives: false,
        addRepaintBoundaries: true,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        itemCount: s.filtered.length,
        itemBuilder: (context, i) => item(s.filtered[i]),
      );
    }
    final columns = constraints.maxWidth >= 1100 ? 3 : 2;
    return GridView.builder(
      key: PageStorageKey('atlas-grid-$sig'),
      scrollCacheExtent: ScrollCacheExtent.pixels(600),
      addAutomaticKeepAlives: false,
      addRepaintBoundaries: true,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        // 单元高度按主题行高 × 文字缩放计算：放大系统字体后依然容纳
        // 卡片三行文字，不再写死 92（详见 AtlasWordTile.gridMainAxisExtent）。
        mainAxisExtent: AtlasWordTile.gridMainAxisExtent(
          MediaQuery.textScalerOf(context),
          Theme.of(context).textTheme,
        ),
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: s.filtered.length,
      // 多列网格才有卡片→详情面板的 morph 空间，单列回落弹层。
      itemBuilder: (context, i) => item(s.filtered[i], morph: true),
    );
  }
}

/// 单张词卡：只订阅自己的进度切片（掌握状态、书签），
/// 进度或书签变化只重建受影响的卡片，而非整页。
class _AtlasWordCard extends ConsumerWidget {
  const _AtlasWordCard({
    required this.wordRef,
    required this.levelLabel,
    required this.topicLabel,
    this.morph = false,
  });

  final WordRef wordRef;
  final String levelLabel;
  final String topicLabel;

  /// 网格多列视图下启用卡片→详情面板的 morph 转场。
  final bool morph;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = ref.watch(
      progressStreamProvider.select((p) => p.value?.cards[wordRef.id]),
    );
    final bookmarked = ref.watch(
      progressStreamProvider.select(
        (p) => p.value?.bookmarks.contains(wordRef.id) ?? false,
      ),
    );
    final scheduler = ref.watch(fsrsSchedulerProvider);
    // morph 起点图与词卡详情头部大图共用同一解析入口，保证「卡片→详情」
    // 过渡两端 URL 一致，不闪图。
    final illusUrl = ref.watch(illusImageUrlProvider((id: wordRef.id, thumb: false)));
    return Row(
      children: [
        Expanded(
          // Builder 提供词卡自身的 BuildContext，用于取卡片 RenderBox
          // 计算全局 rect 作为 morph 起点。
          child: Builder(
            builder: (tileContext) => AtlasWordTile(
              ref: wordRef,
              levelLabel: levelLabel,
              topicLabel: topicLabel,
              isMastered: scheduler.isMastered(card),
              onTap: () => _onTapTile(tileContext, illusUrl),
            ),
          ),
        ),
        IconButton(
          icon: Icon(
            bookmarked ? Icons.star : Icons.star_border,
            color: bookmarked
                ? AppPalette.of(context).accentText
                : AppPalette.of(context).muted,
          ),
          onPressed: () => _toggleBookmark(ref),
        ),
      ],
    );
  }

  /// 点击词卡：满足 morph 条件时飞入详情面板，否则回落底部弹层。
  /// [illusUrl] 为当前风格下的插画 URL（与详情面板同源）。
  Future<void> _onTapTile(BuildContext tileContext, String illusUrl) async {
    if (morph) {
      final reduceMotion = MediaQuery.disableAnimationsOf(tileContext);
      final imageUrl = illusUrl;
      final box = tileContext.findRenderObject();
      final canMorph = shouldMorph(
        isGrid: morph,
        hasImage: imageUrl.isNotEmpty,
        reduceMotion: reduceMotion,
      );
      if (canMorph && box is RenderBox && box.hasSize && !box.size.isEmpty) {
        final from = box.localToGlobal(Offset.zero) & box.size;
        if (!from.isEmpty) {
          await showWordMorph(
            tileContext,
            id: wordRef.id,
            from: from,
            imageUrl: imageUrl,
          );
          return;
        }
      }
    }
    await showWordDetail(tileContext, wordRef.id);
  }

  Future<void> _toggleBookmark(WidgetRef ref) async {
    final store = ref.read(progressStoreProvider);
    final next = <String>{...store.progress.bookmarks};
    if (!next.remove(wordRef.id)) next.add(wordRef.id);
    await store.saveProgress(
      store.progress.copyWith(bookmarks: next.toList(growable: false)),
    );
  }
}
