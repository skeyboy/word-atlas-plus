# D3 实施方案：星图（feature_galaxy）并入图鉴视图

> 决策来源：用户已拍板「星图并入图鉴视图；第 3 位 tab 让给书房（Books/Reading）」。
> 一手证据：线上导航五项为 `today / atlas / read / practice / me`，**无独立星图 tab**；星图是图鉴的第三视图，
> 视图枚举 `grid / list / galaxy`（默认 `grid`），持久化键 `word-atlas:view`，`atlas?view=galaxy` 可深链，
> 搜索时用 `focus` 定位首条结果（`docs/research/me-galaxy.md` §2.1；`docs/research/atlas-books.md` §6.3）。
> 依赖链：`AT-06 → GAL-01 → NAV-01 → NAV-02`（`docs/development-roadmap.md` §4）。
>
> 本文只出方案，不修改任何源码。文中文件/行号均对应当前工作区代码。

---

## 1. 目标态与原则

### 1.1 目标态

| 维度 | 目标 |
| --- | --- |
| 导航 | 两端 shell 均为 **今日 / 图鉴 / 书房 / 练习 / 我的** 五项，无独立星图 tab |
| 星图入口 | 图鉴页内三视图切换（图片 `grid` / 列表 `list` / 星图 `galaxy`），默认 `grid` |
| 深链 | `atlas?view=galaxy` 打开星图视图；旧 `/galaxy` **重定向**到该 URL，不 404 |
| 搜索 | 图鉴搜索命中词后切到星图视图，自动高亮/取景对应星点（线上 `focus` 语义） |
| 依赖 | 只保留 `feature_atlas → feature_galaxy` 单向依赖；反之必须消除 |

### 1.2 设计原则

1. **结构对齐优先，能力不删**：先把星图从一级 tab 搬进图鉴，星点渲染、话题统计、送入学习入口全部保留；
   拖拽/缩放/dwell/两段式点击等能力（GAL-02）作为独立后续步骤，不阻断结构合并。
2. **先解环，再嵌入**：当前代码是 `feature_galaxy → feature_atlas + feature_learn`（见
   `packages/feature_galaxy/pubspec.yaml:20-25`，且 `galaxy_page.dart:6-7,175,187` 真用了它们）。
   若直接让 `feature_atlas` 依赖 `feature_galaxy`，会形成 pub 循环依赖。因此**依赖反转是 Step 1 的前置硬条件**，
   不可跳过（这是对本任务背景中"依赖方向保持 `feature_atlas → feature_galaxy`"的修正：当前代码恰好相反）。
3. **单一数据源**：视图偏好进 `AppSettings.view`（String，`grid/list/galaxy`），沿用 `ProgressStore` +
   `appSettingsProvider` 既有链路；URL `?view=` 只做会话覆盖/深链，不另建持久化 key。
4. **过渡不丢入口**：书房模块未落地前，第 3 位 tab 继续指向星图入口（旧 `GalaxyRoute` 保留为兼容壳）；
   书房就绪后才一次性换成 `ReadRoute`，避免中间态"星图无处可达"。
5. **对外 API 兼容**：`feature_galaxy.dart` barrel 继续导出 `GalaxyPage`，并新增导出 `GalaxyView`；
   `GalaxyPage` 在 Step 3 后才标 `@Deprecated`，给外部调用方一个迁移窗口。

---

## 2. 详细设计

### 2.1 图鉴三视图 UI 与视图偏好持久化

#### 2.1.1 视图枚举与切换控件

新增 `packages/feature_atlas/lib/src/atlas_view.dart`：

```dart
enum AtlasView { grid, list, galaxy }

extension AtlasViewX on AtlasView {
  String get value => name;                 // 'grid' | 'list' | 'galaxy'
  static AtlasView? from(String? v) => AtlasView.values.firstWhere(
        (e) => e.name == v,
        orElse: () => AtlasView.grid,
      );
}
```

`packages/feature_atlas/lib/src/atlas_controller.dart`：

- `AtlasState` 不改（view 属于用户设置，不属于词库筛选状态）。
- 新增方法（写入统一设置通道，与 Me 的 `MeActions._update()` 同构）：

```dart
Future<void> setView(AtlasView view) async {
  final store = ref.read(progressStoreProvider);
  await store.saveSettings(store.settings.copyWith(view: view.value));
  ref.invalidate(appSettingsProvider);
}
```

`packages/feature_atlas/lib/src/atlas_page.dart`：

- `build()` 中解析**优先级**：URL query > 持久化设置 > 默认 grid。

```dart
final settings = ref.watch(appSettingsProvider);
final view = AtlasViewX.from(context.routeData.queryParams['view'] as String?)
    ?? AtlasViewX.from(settings.view)
    ?? AtlasView.grid;
```

  > `context.routeData` 来自 `auto_route` 的 `AutoRouterX`（`auto_route-11.2.0/lib/src/router/auto_router_x.dart:72`）。
  > 这是深链入口；`context.queryParams` 也可，但 `routeData` 在 `AutoTabsRouter` 子路由下更稳。

- AppBar 右侧放 `SegmentedButton<AtlasView>`（线上是 `segmented segmented-icons`，三个图标按钮）：

```dart
appBar: AppBar(
  title: Text(t.atlas.title),
  centerTitle: false,
  actions: [
    Padding(
      padding: const EdgeInsets.only(right: 8),
      child: SegmentedButton<AtlasView>(
        segments: [
          ButtonSegment(value: AtlasView.grid, icon: Icon(Icons.grid_view_rounded),
              label: Text(t.atlas.viewGrid)),
          ButtonSegment(value: AtlasView.list, icon: Icon(Icons.view_list_outlined),
              label: Text(t.atlas.viewList)),
          ButtonSegment(value: AtlasView.galaxy, icon: Icon(Icons.blur_on),
              label: Text(t.atlas.viewGalaxy)),
        ],
        selected: {view},
        showSelectedIcon: false,
        onSelectionChanged: (sel) async {
          final next = sel.first;
          await ref.read(atlasControllerProvider.notifier).setView(next);
          // grid 不写 URL（与线上 `view: e === "grid" ? void 0 : e` 一致）
          context.router.replacePath(next == AtlasView.grid ? '/atlas' : '/atlas?view=${next.value}');
        },
      ),
    ),
  ],
),
```

  - 窄屏（<360）可用 `PopupMenuButton<AtlasView>` 替代，避免三段挤压；本期默认统一用 SegmentedButton，
    实测溢出再降级。
- **galaxy 视图隐藏筛选条与计数**：把 `atlas_page.dart:72-82` 的 `_filters(s,t)` 和「N 个词」计数包进
  `if (view != AtlasView.galaxy) ...`，galaxy 下改显示 `t.atlas.searchInGalaxy`
  （「搜索单词，在星图中定位」，见 `me-galaxy.md` §2.1 / `atlas-books.md` §1.1）。
- 主体分支（`atlas_page.dart:83-90`）：

```dart
Expanded(
  child: switch (view) {
    AtlasView.grid || AtlasView.list => s.filtered.isEmpty
        ? Center(child: Text(t.atlas.noResult))
        : LayoutBuilder(builder: (context, c) => _list(context, c, s, t, progress, scheduler)),
    AtlasView.galaxy => GalaxyView(
        focusIds: _focusIds(s),                 // 见 2.4
        onWordTap: (id) => showWordDetail(context, id),
        // onTopicTap 不传 → 用 GalaxyView 内置话题 BottomSheet（见 2.2.2）
        // onStartLearning 不传 → 隐藏「送入学习」按钮（feature_atlas 不依赖 feature_learn）
      ),
  },
)
```

  > `grid/list` 两视图暂共用现有 `_list()`（内部已按 `Breakpoints.compact` 在GridView/ListView 间切换，
  > 见 `atlas_page.dart:173-191`）：`grid` 对应宽屏网格，`list` 强制走 ListView。真正独立的卡片样式与虚拟滚动
  > 属 AT-04/AT-05，不在本方案范围。
  > **功能差异（需知悉）**：嵌入图鉴的星图默认不显示「送入学习」按钮（避免 `feature_atlas → feature_learn`
  > 新依赖）；旧第 3 位星图 tab 因宿主注入仍保留该按钮。若产品要求图鉴内也有，后续把
  > `onStartLearning` 回调经宿主 provider 注入即可（接口已预留）。

#### 2.1.2 视图偏好持久化结论

**结论：放 `AppSettings.view`（core 域模型），不新建独立 `word-atlas:view` key。**

理由：
1. 项目已有统一设置链路：`ProgressStore.saveSettings()` → `word-atlas:settings` JSON
   （`packages/storage/lib/src/local_progress_store.dart:15,54-57`）→ `appSettingsProvider`
   （`packages/ui_kit/lib/src/state/app_providers.dart:25-26`），无需新增 provider 或端口方法。
2. 视图偏好随备份导出/恢复（`local_progress_store.dart:65-85`），跨设备一致；独立 key 会漏备份。
3. 旧备份缺 `view` 字段时 freezed `@Default('grid')` 自动回落，**无需 `Progress.version` 迁移**。
4. 与并行决策 D1（Books/Reading 状态倾向并入 `Progress` 以统一备份）方向一致，避免再开一套隔离存储。

具体改动：
- `packages/core/lib/src/domain/progress.dart:131-149` 的 `AppSettings` 增加：

```dart
@Default('grid') String view,   // 'grid' | 'list' | 'galaxy'，UI 层用 AtlasViewX 解析
```

- 重新生成 `packages/core/lib/src/domain/progress.freezed.dart` / `progress.g.dart`
  （`melos run generate`，见 `melos.yaml`）。
- **不**在 `AtlasState` 里复制一份 view，避免双源。

> 备选（若产品坚持"视图偏好不进备份"）：在 `packages/storage` 新增 `AtlasViewStore` 端口 +
> `word-atlas:view` 独立 SharedPreferences key，provider 放 ui_kit。此路径与线上 localStorage 字面一致，
> 但多一个端口、备份需单独处理；本方案不采用，留给 lead 确认。

#### 2.1.3 本地化新增 key

`packages/localization/lib/i18n/{zh,en}.json` 新增（改完跑 `melos run generate` 触发 slang）：

```jsonc
"atlas": {
  "viewGrid": "图片视图", "viewList": "列表视图", "viewGalaxy": "星图视图",
  "searchInGalaxy": "搜索单词，在星图中定位"
},
"nav": { "read": "书房" }
```

> 注意：localization 文件可能由其他 agent 负责；实施前需与 owner 同步，避免覆盖冲突（本轮只读）。

---

### 2.2 feature_galaxy 改造：独立页 → 可嵌入 widget

#### 2.2.1 依赖反转（前置硬条件）

| 文件 | 改动 |
| --- | --- |
| `packages/feature_galaxy/pubspec.yaml:20-25` | **删除** `word_atlas_feature_atlas` 与 `word_atlas_feature_learn` 两项依赖 |
| `packages/feature_atlas/pubspec.yaml` | **新增** `word_atlas_feature_galaxy: path: ../feature_galaxy` |
| `packages/feature_galaxy/lib/src/galaxy_page.dart:6-7` | 移除 `feature_atlas` / `feature_learn` import；`showWordDetail`/`pendingLearnIdsProvider` 改为外部回调 |
| `apps/{mobile,desktop}/lib/src/routes.dart:1-7` | 临时给 `GalaxyRoute.page` 的 builder 注入回调（见下方兼容壳），Step 3 随路由一起删除 |

> 为什么必须做：`feature_galaxy` 当前依赖 `feature_atlas`（`showWordDetail`）与 `feature_learn`
> （`pendingLearnIdsProvider`）。`feature_atlas` 若再依赖 `feature_galaxy` 就是循环依赖，pub 解析会失败。
> 回退方案见 §5.1（拆 `feature_galaxy_view` 独立包）。

#### 2.2.2 文件拆分与类签名

新增 `packages/feature_galaxy/lib/src/galaxy_view.dart`，把 `galaxy_page.dart:204-383`
的 `_GalaxyCanvas` / `_GalaxyCanvasState` / `_GalaxyPainter` 整体迁入并**提升为公开 widget**：

```dart
/// 可嵌入的星图视图：只依赖 core / ui_kit / riverpod，不含页面级依赖。
class GalaxyView extends ConsumerStatefulWidget {
  const GalaxyView({
    super.key,
    this.focusIds = const <String>[],
    this.onWordTap,
    this.onTopicTap,
    this.onStartLearning,
    this.showStats = false,
  });

  /// 搜索/深链要聚焦的词 id；只影响高亮与取景，不进 controller state。
  final List<String> focusIds;
  final ValueChanged<String>? onWordTap;             // 为空时点击词不打开词卡
  final ValueChanged<TopicStat>? onTopicTap;         // 为空时沿用内置话题 BottomSheet
  final ValueChanged<List<String>>? onStartLearning; // 话题面板「送入学习」回调
  final bool showStats;                              // 嵌入图鉴时关闭顶部三张统计卡

  @override
  ConsumerState<GalaxyView> createState() => GalaxyViewState();
}
```

- **Controller 不改**：`GalaxyViewState.build()` 仍 `ref.watch(galaxyControllerProvider)`，
  数据源、星点坐标、话题统计全部复用 `packages/feature_galaxy/lib/src/galaxy_controller.dart:91-200`。
- 话题 BottomSheet（`galaxy_page.dart:91-201`）迁到 `galaxy_view.dart` 内部方法 `_showTopic()`：
  - 词卡行 `onTap` → `onWordTap?.call(star.id)`（原 `:175`）。
  - 「送入学习」 → `onStartLearning?.call(topic.pendingIds)`（原 `:186-190`）；**回调为空时隐藏该按钮**，
    避免嵌入态因为缺 `pendingLearnIdsProvider` 而崩。
- `showStats: false` 时不渲染 `galaxy_page.dart:29-60` 的三张统计卡（图鉴已有自己的计数区）。
- 底部 hint 文案（`galaxy_page.dart:67-83`）在嵌入态保留一行，或由 `AtlasPage` 的 `searchInGalaxy` 代替；
  推荐后者，避免重复文案。

#### 2.2.3 GalaxyPage 兼容壳

`packages/feature_galaxy/lib/src/galaxy_page.dart` 保留类名与 `@RoutePage()`，降级为薄壳：

```dart
@RoutePage()
class GalaxyPage extends StatelessWidget {
  const GalaxyPage({
    super.key,
    this.onWordTap,
    this.onStartLearning,
  });

  /// 由宿主注入，避免 feature_galaxy 反向依赖 feature_atlas / feature_learn。
  final void Function(BuildContext context, String id)? onWordTap;
  final ValueChanged<List<String>>? onStartLearning;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(Translations.of(context).galaxy.title)),
        body: SafeArea(
          child: GalaxyView(
            onWordTap: (id) => onWordTap?.call(context, id),
            onStartLearning: onStartLearning,
            showStats: true,
          ),
        ),
      );
}
```

宿主 `apps/{mobile,desktop}/lib/src/routes.dart` 在 Step 1/2 临时用 `Consumer` 注入实现
（宿主本身依赖 feature_atlas 与 feature_learn，不会成环）：

```dart
class GalaxyRoute extends PageRouteInfo<void> {
  const GalaxyRoute() : super(GalaxyRoute.name);
  static const String name = 'Galaxy';
  static PageInfo page = PageInfo(name, builder: (_) => const _GalaxyHost());
}

class _GalaxyHost extends ConsumerWidget {
  const _GalaxyHost({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => GalaxyPage(
        onWordTap: (ctx, id) => showWordDetail(ctx, id),
        onStartLearning: (ids) =>
            ref.read(pendingLearnIdsProvider.notifier).set(ids.join(',')),
      );
}
```

Step 2 删除 `GalaxyRoute` 与 `_GalaxyHost` 后，`GalaxyPage` 失去唯一内部调用方，但**仍保留导出**一个过渡周期。

#### 2.2.4 barrel 过渡

`packages/feature_galaxy/lib/feature_galaxy.dart`：

```dart
export 'src/galaxy_controller.dart';
export 'src/galaxy_page.dart';      // 保留兼容，Step 3 后标 @Deprecated
export 'src/galaxy_view.dart';      // 新增：图鉴嵌入入口
```

#### 2.2.5 改动文件清单（feature_galaxy/atlas）

| 文件 | 动作 |
| --- | --- |
| `packages/feature_galaxy/pubspec.yaml` | 删 atlas/learn 依赖 |
| `packages/feature_galaxy/lib/src/galaxy_view.dart` | 新建（画布 + painter + 话题面板 + focus） |
| `packages/feature_galaxy/lib/src/galaxy_page.dart` | 瘦身成兼容壳 |
| `packages/feature_galaxy/lib/feature_galaxy.dart` | barrel 增导出 |
| `packages/feature_atlas/pubspec.yaml` | 加 galaxy 依赖 |
| `packages/feature_atlas/lib/src/atlas_view.dart` | 新建枚举 |
| `packages/feature_atlas/lib/src/atlas_controller.dart` | 加 `setView` |
| `packages/feature_atlas/lib/src/atlas_page.dart` | 三视图切换 / galaxy 嵌入 / 筛选隐藏 / focus |
| `packages/core/lib/src/domain/progress.dart` | `AppSettings.view` + 重新生成 g/f |
| `packages/localization/lib/i18n/{zh,en}.json` | 新增文案 + slang 生成 |

---

### 2.3 路由与导航迁移

#### 2.3.1 旧 `/galaxy` 深链重定向（技术点标注）

**推荐：用 auto_route 原生 `RedirectRoute`，无需自定义 wrapper 或守卫。**
版本说明：`apps/{mobile,desktop}/pubspec.yaml` 声明 `auto_route: ^11.2.0`，`pubspec.lock` 锁定 **11.2.0**；
team-lead 另核对 **11.1.0** 同样支持该 API，两版本签名与位置一致（`auto_route-11.x/lib/src/route/auto_route_config.dart:315`），
因此结论对 11.1/11.2 均成立。

- 定义位置：`auto_route-11.1.0` 与 `auto_route-11.2.0` 的
  `lib/src/route/auto_route_config.dart:315`（`class RedirectRoute extends AutoRoute`，至 `:331`），
  构造函数 `RedirectRoute({required String path, required String redirectTo, ...})`，内部用 `PageInfo.redirect`
  哑页面（`page_info.dart:42-43`），无实际 page；`PageRouteInfo.redirectedFrom` 记录来源。
- 匹配行为：`route_matcher.dart:40-66` 在命中 RedirectRoute 后用 `redirectTo` 重新匹配，并**合并原 query**
  （`...uri.queryParametersAll`），所以 `/galaxy?focus=abc` → `/atlas?view=galaxy&focus=abc`。
- 在 `apps/{mobile,desktop}/lib/src/router.dart` 根级加一条（与 `MainRoute` 同级）：

```dart
AutoRoute(
  page: MainRoute.page,
  initial: true,
  children: [
    AutoRoute(page: TodayRoute.page, initial: true),
    AutoRoute(page: AtlasRoute.page),
    // Step 2 起：AutoRoute(page: GalaxyRoute.page) 删除
    AutoRoute(page: ReadRoute.page),   // /read 书房壳（见 2.3.2）
    AutoRoute(page: PracticeRoute.page),
    AutoRoute(page: MeRoute.page),
  ],
),
AutoRoute(page: LearnRoute.page, path: '/learn'),
RedirectRoute(path: '/galaxy', redirectTo: '/atlas?view=galaxy'),  // 新增
```

  > **不确定点（需实测）**：`RedirectRoute` 是根级 fullMatch，目标是 `MainRoute` 的子路由，
  > 依赖 auto_route 为无显式 path 的子路由生成 `/atlas`（`defaultPathGenerator = toKebabCase(name)`，
  > `auto_route_config.dart:716`）。Step 2 必须真机/桌面验证 `/galaxy` 能落到图鉴的 galaxy 视图。
  > **回退（若 path 前缀不匹配）**：不删 `GalaxyRoute`，把它的 builder 换成 redirect shim：
  > `initState` 中 `context.router.replacePath('/atlas?view=galaxy')`，build 返回一个进度圈。
  > 这样 URL 仍可达，只是多一帧中转。

- 同时在 Step 2 删除 `apps/{mobile,desktop}/lib/src/routes.dart:33-38` 的 `GalaxyRoute` 类
  （连同 2.2.3 的 `_GalaxyHost`），确认无 `GalaxyRoute()` 引用后执行，避免与 `RedirectRoute` 的
  `/galaxy` path 撞车。`GalaxyPage` 类本身保留（barrel 兼容导出）。

#### 2.3.2 ReadRoute 占位（书房壳）

`atlas-books.md` §6.3 契约：`ReadRoute`(/read) 为第 3 位 tab，query `tab=short|books`；
`BookDetailRoute`(/books/:id)、`ChapterRoute`(/books/:id/:n) 属 `feature_books`。本方案只做宿主层占位：

```dart
// apps/{mobile,desktop}/lib/src/routes.dart
class ReadRoute extends PageRouteInfo<void> {
  const ReadRoute() : super(ReadRoute.name);
  static const String name = 'Read';
  static PageInfo page = PageInfo(name, builder: (_) => const ReadShellPlaceholder());
}

class ReadShellPlaceholder extends StatelessWidget {
  const ReadShellPlaceholder({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(Translations.of(context).nav.read)),
        body: Center(child: Text(Translations.of(context).common.loading)),
      );
}
```

- 书房模块交付后，把 `ReadShellPlaceholder` 换成 `BooksReadingTabs`（短文 / 原版书），
  并把 `BookDetailRoute` / `ChapterRoute` 作为 `ReadRoute` 子路由挂入；**宿主 shell 的 5 项顺序不变**。
- 不要在 Step 1 就引入 `ReadRoute`：会引用空路由且把星图入口提前撤掉。

#### 2.3.3 shell 改动

移动 `apps/mobile/lib/src/shell.dart`：

| 位置 | 改动 |
| --- | --- |
| `_destinations[2]`（`:15-21`） | `Icons.blur_on` → `Icons.menu_book`（书房） |
| `AutoTabsRouter.routes[2]`（`:26-32`） | `GalaxyRoute()` → `ReadRoute()` |
| `labels[2]`（`:36-42`） | `t.nav.galaxy` → `t.nav.read` |

桌面 `apps/desktop/lib/src/shell.dart`：

| 位置 | 改动 |
| --- | --- |
| `_icons[2]`（`:21-27`） | `Icons.blur_on` → `Icons.menu_book` |
| `AutoTabsRouter.routes[2]`（`:47-53`） | `GalaxyRoute()` → `ReadRoute()` |
| `labels[2]`（`:57-63`） | `t.nav.galaxy` → `t.nav.read` |
| 快捷键（`:70-79`） | **无需改映射**：`_digitKeys[i]` 按 `labels` 索引生成，`Alt/Ctrl/⌘+3` 自动指向书房 |
| 折叠提示（`:338`） | 文案仍是「Alt/⌘+1–5 切换」，顺序与线上一致，保留 |

> "顺序调整"的准确含义：**只替换第 3 位，其余 4 位不动**。线上顺序为 今日/图鉴/书房/练习/我的，
> 不需要把星图挪到别处。若产品另有意调整 1~5 顺序，需另行确认（见汇报"需 lead 确认"）。

---

### 2.4 搜索 focus：切到星图时定位命中词

线上行为：`atlas?view=galaxy&focus=<首条搜索结果.id>`，星图 `flyTo` 该星；当前 Flutter 没有 flyTo。
**最小可行做法（不新增 provider、不改 controller）**：

1. `AtlasPage._focusIds(s)`：
   - 若 `context.routeData.queryParams['focus']` 非空 → 用该 id（单元素）；
   - 否则若 `s.query.trim().isNotEmpty` → `s.filtered.take(8).map((r) => r.id).toList()`（首条为主焦点）；
   - 否则空列表。
2. `GalaxyView` 内部 `GalaxyViewState` 持有解析后的焦点集合；在 `_GalaxyPainter.paint()` 中对
   `state.stars.where((s) => focusIds.contains(s.id))` 额外画 **金色外环 + 脉冲圆**（复用现有 `phase` 6s 呼吸值），
   这是"看得见"的 focus。
3. 取景（可选但推荐）：`GalaxyViewState` 计算焦点星坐标均值 `(fx, fy)`，对 `CustomPaint` 施加
   `Transform.translate(offset: Offset((0.5 - fx) * size.width, (0.5 - fy) * size.height))`，
   让焦点星落在画布中心；用 200ms `AnimationController` 插值即得轻量"flyTo"观感。
   - 无焦点或 id 不在 `GalaxyState.stars`（例如筛选后词不在星图）→ 不变换、不高亮，静默降级。
4. 点击焦点星 → `onWordTap` → `showWordDetail`，闭环与线上一致。
5. 后续 GAL-02 补齐手势后，把第 3 步的静态/短插值升级为真正的 flyTo + 350ms 开卡，接口不变
   （`focusIds` 仍是唯一输入）。

> 复用现成接口，不新增数据通道：
> - `AtlasState.filtered`（`atlas_controller.dart:22-30`）已返回搜索/筛选后的 `List<WordRef>`，直接取 id 集合；
> - `GalaxyState.stars`（每颗含 `id/word/zh/x/y/topic/status`）与 `TopicStat.cx/cy/pendingIds`
>   （`galaxy_controller.dart:13-88`）提供归一化坐标，高亮/取景均在此完成；
> - 点击星点打开词卡复用 `AtlasController.entry(id)`（`atlas_controller.dart:56-63`）与 `showWordDetail`；
> - 无 flyTo 相机、无新 provider；不需要改搜索算法（AT-01 另做）。

---

### 2.5 平台交互差异与 GAL-02 取舍

| 能力 | 线上 Web（一手 `me-galaxy.md` §2.4） | 当前 Flutter | 本方案 Step 1/2 | Step 3（GAL-02） |
| --- | --- | --- | --- | --- |
| 点击拾取 | 鼠标 16px / 触摸 26px 命中半径 | `onTapUp`，簇心 0.018 / 退化最近星 0.0009（`galaxy_page.dart:238-270`） | **保持现状**，两端一致 | 保留并调命中半径 |
| 拖拽旋转 | `pointermove` 单指改 yaw/pitch，`moved>8` 不误触 | 无 | 不补 | 补：pointer 状态机 + `moved` 阈值 |
| 缩放 | wheel `dist*=exp(deltaY*0.0012)` + 双指 pinch | 无 | 不补 | 桌面 wheel / 移动 pinch |
| hover 词卡 | 鼠标 dwell 120ms 显示、离开 260ms 隐藏 | 无 | 不补；桌面仍靠点击 | 桌面补 dwell |
| 两段式点击 | 触摸首次预览、第二次打开 | 无 | 不补；移动单段点击 | 移动补两段式 |
| flyTo | 命中后 350ms 打开词卡 | 无 | 见 2.4 轻量取景 | 升级为动画 flyTo |

**结论：本期（Step 1/2）不补齐 GAL-02，保持 `onTapUp` 点击拾取。**
理由：并入是结构/入口问题，手势涉及渲染坐标、拾取半径与平台判定，独立成 Step 3 可单独回归；
且 Step 1/2 星图仍可通过第 3 位 tab 到达，不存在"功能临时消失"。
Step 3 状态机直接采用 `docs/research/me-galaxy.md` §5.3 的 `idle | dragging | pinching | dwelling`
定义，`GalaxyViewState` 从 `ConsumerState` 扩展即可，无需重构 widget 树。

---

### 2.6 分期与过渡总览

| 阶段 | 做什么 | 第 3 位 tab | 星图可达性 |
| --- | --- | --- | --- |
| Step 1 | 解环 + 抽 `GalaxyView` + 图鉴三视图 + focus + 偏好持久化 | 仍为星图（旧 `GalaxyRoute` 兼容壳） | 图鉴内 + 旧 tab 双入口 |
| Step 2 | 书房落地后：删 `GalaxyRoute`、加 `ReadRoute` 占位/真壳、`/galaxy` 重定向、shell 换图标 | 书房（先占位壳） | 仅图鉴 galaxy 视图 + 深链重定向 |
| Step 3 | GAL-02 手势状态机、flyTo、语义标签；`GalaxyPage` 标 deprecated | 不变 | 不变 |

每步均可独立编译、独立验收（验收见 §3 / §6）。Step 2 与 Step 3 可并行，但 Step 3 依赖 Step 1 的 `GalaxyView`。

---

## 3. 分期实施步骤（每步可独立验收）

### Step 1 — 结构并入（对应 AT-06 + GAL-01 前半）

**做：**
1. 反转依赖：`feature_galaxy/pubspec.yaml` 删 atlas/learn；`feature_atlas/pubspec.yaml` 加 galaxy。
2. 新建 `galaxy_view.dart`，抽出画布/painter/话题面板，`GalaxyView` 公开；`galaxy_page.dart` 瘦身为兼容壳。
3. `apps/{mobile,desktop}/routes.dart` 的 `GalaxyRoute.builder` 用 `_GalaxyHost`（Consumer）注入 `showWordDetail` / pending ids，
   保证旧 tab 功能零回退。
4. `core/AppSettings` 加 `view` 字段 + 重新生成；`atlas_view.dart` + `atlas_controller.setView`；
   `atlas_page.dart` 三视图切换、galaxy 隐藏筛选、`GalaxyView` 嵌入、focus 传参。
5. 本地化新增 key + slang 生成。
6. barrel 增导出 `GalaxyView`。

**可交付状态 / 验收：**
- 两端编译通过（`melos run analyze`、`melos run build:mobile`、`melos run build:desktop`）。
- 图鉴 AppBar 可见三视图切换；默认 grid；切到 galaxy 复用现有星空画布；重启保持上次视图。
- galaxy 视图下筛选条与计数隐藏，显示「搜索单词，在星图中定位」。
- 搜索命中词后点星图视图，首条命中星有高亮/居中；点击可打开词卡。
- 旧第 3 位星图 tab 仍可用，词卡与「送入学习」不回退。
- `feature_galaxy` 不再 import `feature_atlas` / `feature_learn`（grep 验证）。

### Step 2 — 导航让位（对应 NAV-01 / NAV-02，依赖书房骨架就绪）

**做：**
1. `apps/{mobile,desktop}/routes.dart`：删 `GalaxyRoute`，加 `ReadRoute` + `ReadShellPlaceholder`
   （书房交付后替换其内部实现）。
2. `router.dart`：children 第 3 位换 `ReadRoute`；根级加 `RedirectRoute(path:'/galaxy', redirectTo:'/atlas?view=galaxy')`。
3. `shell.dart`：`_destinations/_icons[2]` 换书本图标、`labels[2]` 换 `t.nav.read`；快捷键按索引自动跟随。
4. 真实验证 `/galaxy` 重定向；若不生效启用 2.3.1 的 redirect shim 回退。
5. 清理 `GalaxyPage` 的 `_GalaxyHost` 兼容注入代码（保留 `GalaxyPage` 类与 barrel 导出）。

**可交付状态 / 验收：**
- 两端底栏/侧栏为 今日/图鉴/书房/练习/我的；第 3 位可点进 ReadRoute（占位或真壳）。
- `/galaxy` 与 `GalaxyRoute()` 命名的旧入口都不再存在；直接输入 `/galaxy` 落到 `atlas?view=galaxy`。
- 桌面 `Alt/Ctrl/⌘+1~5` 分别切到五项；折叠态 tooltip 正确。
- 图鉴内 galaxy 视图仍可用（Step 1 成果不回退）。

### Step 3 — 手势与语义（对应 GAL-02）

**做：**
1. `GalaxyViewState` 引入 `idle/dragging/pinching/dwelling` 状态与 pointer Map、`movedDistance`、`dwellTimer`。
2. 桌面：wheel 缩放、鼠标 hover 120ms dwell 词卡提示、点击 flyTo 后 350ms 开卡。
3. 移动：单指拖拽旋转、双指 pinch、`moved>8` 抑制点击、两段式点击（首次预览、第二次打开）。
4. 语义标签：「词汇星图：N 颗星，已点亮 M 颗。可拖动旋转、滚动缩放，选择星星查看词卡。」
5. `GalaxyPage` 标 `@Deprecated('使用 AtlasPage 的 galaxy 视图或 GalaxyView')`；下个版本再删类与 barrel 导出。

**可交付状态 / 验收：**
- 按 `me-galaxy.md` §5.3 状态机逐条通过；拖动不误触词卡；触摸两次才打开；桌面滚轮缩放生效。
- 搜索 focus 升级为 flyTo 动画后仍命中正确星点。

---

## 4. 任务映射表

| 任务 ID | 来源 | 本方案落点 | 交付 Step | 验收要点 |
| --- | --- | --- | --- | --- |
| **AT-06** | atlas-books.md §6.1 | §2.2 依赖反转 + `GalaxyView` 抽出；§2.1 图鉴三视图嵌入 | Step 1 | 图鉴内可见星图视图；`feature_atlas → feature_galaxy` 单向；无循环依赖 |
| **GAL-01** | me-galaxy.md §6 | §2.2 入口迁移 + §2.3.1 `/galaxy` 重定向 + §2.4 focus | Step 1（迁移）+ Step 2（重定向） | 三视图可切且可持久化；旧深链不 404；搜索可 focus 首条结果 |
| **GAL-02** | me-galaxy.md §6 | §2.5 / §3 Step 3 手势状态机 | Step 3 | 拖拽/缩放/dwell/两段式逐条按 §5.3 验收；拖动不误触 |
| **NAV-01** | me-galaxy.md §6 | §2.3.2 `ReadRoute` 占位/真壳 + §2.3.1 删 `GalaxyRoute` | Step 2 | 两端五 tab 对齐线上；`ReadRoute` deep link 不崩；星图在图鉴内仍可达 |
| **NAV-02** | me-galaxy.md §6 | §2.3.3 两端 shell 图标/标签/快捷键 | Step 2 | 1–5 切五项；第 3 位为书房；折叠 tooltip 正确 |

依赖顺序严格遵循 `development-roadmap.md` §4：`AT-06 → GAL-01 → NAV-01 → NAV-02`；
`GAL-02` 在 `GAL-01` 之后、`GAL-01` 的重定向完成后可与 `NAV-01` 并行推进。

---

## 5. 风险与回退方案

### 5.1 循环依赖（高）

- 风险：`feature_galaxy` 依赖 `feature_atlas`/`feature_learn`，直接反向引用将 pub 解析失败。
- 缓解：Step 1 先解环（回调注入），再让 `feature_atlas` 依赖 `feature_galaxy`。
- 回退：若解环成本超预期，拆出新包 `packages/feature_galaxy_view/`（只依赖 core/ui_kit/riverpod），
  `feature_atlas` 依赖它；`feature_galaxy` 保留旧页并也依赖它。代价是多一个包，但彻底无环。

### 5.2 RedirectRoute 匹配不确定（中）

- 风险：`RedirectRoute` 目标是 `MainRoute` 的子路由，path 前缀是否稳定需实测（见 §2.3.1 不确定点标注）。
- 回退：保留 `GalaxyRoute` 不删，builder 改成 `replacePath('/atlas?view=galaxy')` 的 shim；
  视觉上多一帧进度圈，但 URL 与功能均正确。

### 5.3 视图偏好进备份（中）

- 风险：用户导入旧备份后，视图偏好被重置为 `grid`（因为旧备份无 `view` 字段）。
- 缓解：这符合"缺字段回落默认"的预期；若产品认为不该随备份恢复，改用独立 `word-atlas:view` key
  （见 §2.1.2 备选）。

### 5.4 书房未就绪导致空 tab（高）

- 风险：Step 2 提前执行会出现第 3 位空白或引用空路由。
- 缓解：Step 2 的前置条件是"书房骨架（BK-05）已落地"；未就绪时停留在 Step 1 过渡态
  （第 3 位仍是星图入口），不强行换 tab。占位壳仅用于骨架已编译、内容尚未填充的场景。

### 5.5 `replacePath` 可能重建 AutoTabsRouter 栈（中）

- 风险：用户切换视图时 `context.router.replacePath('/atlas?view=galaxy')` 可能重置图鉴内部滚动/筛选状态。
- 回退：去掉 URL 同步，只保留 `setView` 写入 `AppSettings`；深链进入仍由 `?view=` 解析，
  只是用户手动切换不改地址栏（可接受，线上也是"切视图才写 URL"，非强制）。

### 5.6 本地化与 generate 冲突（低）

- 风险：i18n json / generated 文件由其他 agent 维护，可能被覆盖。
- 缓解：实施前同步 owner；生成命令统一 `melos run generate`，避免手工改 `strings_*.g.dart`。

---

## 6. 验收清单

**Step 1（结构并入）**
- [ ] `packages/feature_galaxy/pubspec.yaml` 无 `word_atlas_feature_atlas` / `word_atlas_feature_learn`
- [ ] `packages/feature_atlas/pubspec.yaml` 含 `word_atlas_feature_galaxy`
- [ ] `feature_galaxy.dart` 同时导出 `GalaxyPage` 与 `GalaxyView`
- [ ] 图鉴三视图切换可见，默认 grid，重启后保持上次选择
- [ ] galaxy 视图隐藏 `_filters` 与计数，显示定位提示文案
- [ ] 搜索命中后切 galaxy，首条命中星高亮/居中；点击打开词卡
- [ ] 旧第 3 位星图 tab 仍可用，「送入学习」不回退
- [ ] 两端 `melos run analyze` / build 通过

**Step 2（导航让位）**
- [ ] 两端 shell 五项顺序为 今日/图鉴/书房/练习/我的，第 3 位图标为书本
- [ ] `GalaxyRoute` 已从两端 `routes.dart` / `router.dart` / `shell.dart` 移除
- [ ] `/galaxy` 深链落到 `atlas?view=galaxy`（或 shim 回退生效），不 404
- [ ] `ReadRoute`(/read) 可进入，占位壳文案正确；书房交付后热水替换无 shell 改动
- [ ] 桌面 `Alt/Ctrl/⌘+1~5` 对应五项，折叠 tooltip 正确

**Step 3（手势，可选交付）**
- [ ] 拖拽后 `moved>8` 不打开词卡
- [ ] 桌面滚轮缩放生效；鼠标 hover 120ms 出提示、离开 260ms 隐藏
- [ ] 移动双指 pinch 缩放；触摸首次预览、第二次打开
- [ ] 语义标签文案完整；focus flyTo 后命中星点正确
- [ ] `GalaxyPage` 已标 `@Deprecated`，barrel 仍可导入（兼容窗口）

---

## 7. 需 lead 确认的点

1. **视图偏好落点**：本方案推荐 `AppSettings.view`（随备份、无新端口）；是否接受"导入旧备份会重置为 grid"？
   若要求与线上 localStorage 完全等价，改用独立 `word-atlas:view` key。
2. **依赖反转方式**：本方案推荐"解环 + 宿主回调注入兼容壳"；是否接受（Step 1 需同时改两个 pubspec 与 routes.dart）？
   备选是拆 `feature_galaxy_view` 新包。
3. **Step 2 时机**：书房骨架（BK-05）未就绪前，第 3 位是否按方案继续保留星图入口到书房 ready？
   还是接受一个明确的 `ReadRoute` 占位壳先换 tab？本方案推荐后者仅在骨架已编译时启用。
4. **GAL-02 是否本期补齐**：本方案推荐不补，Step 3 独立交付；若要求一次到位，需把 Step 3 并入 Step 1 并追加手势回归。
5. **自动重定向实现**：推荐 `RedirectRoute`（11.1.0 / 11.2.0 均原生支持，位置 `auto_route_config.dart:315`；
   lock 文件为 11.2.0）；只需 Step 2 实测目标 path 前缀，失败则用 redirect shim 回退。
6. **快捷键含义**：本方案按线上顺序「今日/图鉴/书房/练习/我的」只替换第 3 位，不重排其余 1~5；若产品有其他顺序要求请确认。
