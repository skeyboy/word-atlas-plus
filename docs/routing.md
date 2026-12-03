# 路由分层与管理

本文记录「词光 · Word Atlas Plus」的路由分层、完整 path 表、必须守住的不变量，以及已经踩过的坑。改动 `apps/*/lib/src/router.dart`、`routes.dart`、`shell.dart` 或任何跨包页面注册前请先读一遍。

## 1. 分层：宿主 shell ↔ 模块页面

```
apps/desktop|mobile/lib/
├── src/router.dart   AppRouter（@AutoRouterConfig，RootStackRouter）：唯一的根路由表
├── src/routes.dart   手写 PageRouteInfo 适配器：把各 feature 包里的 @RoutePage 页面聚合进宿主
├── src/shell.dart    MainShell：AutoTabsRouter + 平台外壳（desktop 侧边栏 / mobile NavigationBar）
└── src/router.gr.dart 生成物（入库），只包含宿主本包内的 @RoutePage（即 MainShell）

packages/feature_*/
└── lib/src/*_page.dart  @RoutePage() 页面 widget
```

要点：

- **业务页面不拥有路由表**。feature 包只声明 `@RoutePage()`，路径、参数解析、是否深链全部由宿主的 `router.dart` + `routes.dart` 决定。
- auto_route 的生成器只扫描宿主目录，因此 `router.gr.dart` 里只有 `MainShell`；跨包页面的 `PageRouteInfo` 由 `routes.dart` 手写（`TodayRoute` / `AtlasRoute` / `BookDetailRoute` / …）。新增页面时**两处都要改**：`routes.dart` 加适配器，`router.dart` 加 `AutoRoute`。
- `MainShell` 内部再挂一层 `AutoTabsRouter`（5 个 tab），它是嵌套的 `RoutingController`；tab 的 activeIndex 属于**路由状态**，不属于页面状态。
- desktop 与 mobile 共享同一张路由表（`router.dart`、`routes.dart` 两端逐字相同），只有 `shell.dart` 的呈现方式不同。任何一侧改动路径，必须同步另一侧，并同步更新本文与两端测试。

## 2. 完整 path 表

| href | 页面（PageInfo） | 层级 | 深链 | 参数 | 说明 |
| --- | --- | --- | --- | --- | --- |
| `/` | Today | MainShell 子路由（initial） | 是 | — | 子路由未声明 path，空 path 即 `/` |
| `/atlas` | Atlas | MainShell 子路由 | 是 | query：`view=grid\|galaxy`、`topic`、`level`、`q` | 星图视图复用该页的 `view=galaxy` |
| `/read` | Read（ReadingPage） | MainShell 子路由 | 是 | query：`tab=articles\|books` | 短文 / 原版书双 tab 壳 |
| `/practice` | Practice | MainShell 子路由 | 是 | — | 专项入口全在这页内 |
| `/me` | Me | MainShell 子路由 | 是 | — | 全部设置 section |
| `/learn` | Learn | 顶层全屏 | 是 | 通过 `pendingLearnIdsProvider` + `PendingSessionIntent` 传会话，不在 URL 里 | push 覆盖 shell，pop 回到原 tab |
| `/books` | Books | 顶层，`fullMatch: true` | 是 | — | 书架；fullMatch 防止吞掉 `/books/:id` |
| `/books/:id` | BookChaptersPage (`BookDetail`) | 顶层，`fullMatch: true` | 是 | path `id`；应用内走 `BookDetailArgs` | `fullMatch` 防止吞掉章节深链 |
| `/books/:id/chapter/:chapter` | Chapter | 顶层 | 是 | path `id`、`chapter`(int)；query `titleZh` | 两个入口共用 `PageInfo.builder` 的 `orElse` 回填 |
| `/galaxy` | —（`RedirectRoute`） | 顶层 | 是 | — | 302 到 `/atlas?view=galaxy` |
| —（无 path） | Article | 顶层，仅路由对象 | 否 | `ArticleArgs.id` | 仅 `context.router.push(ArticleRoute(id: ...))` 使用；短文列表当前用 `Navigator.push` 直接打开页面，未接深链 |

`packages/feature_galaxy` 的 `GalaxyPage` 已随「星图并入图鉴」下线：文件仍在包里（历史兼容壳），但**未注册进任何宿主的路由表**，也没有调用点。不要为它新增 path；星图入口统一是 `/atlas?view=galaxy`。

## 3. 不变量（改路由前必须满足）

1. **router 实例应用级唯一。**
   `apps/*/lib/src/router.dart` 导出 `appRouterProvider`（`Provider<AppRouter>`），`app.dart` 用 `ref.watch(appRouterProvider)` 拿实例，再调 `.config()`。
   `RootStackRouter.delegate()` 在 auto_route 11.2.0 是**按 router 实例**惰性缓存的（`_lazyRootDelegate ??= AutoRouterDelegate(this, ...)`），`routeInfoProvider` 与 `backButtonDispatcher` 也是实例级缓存。所以只要 router 实例不变，`build` 里反复 `.config()` 是安全的；一旦 `build` 里 `AppRouter()`，每次重建都会换 delegate。
2. **`WordAtlasApp` 可以因为 settings 重建，theme 必须实时生效。**
   修复「设置变更重置导航栈」时不要用 `const`/缓存把整个 `WordAtlasApp` 冻住；只要求 router 实例稳定。
3. **tab 子路由必须显式写小写 `path`，且不能以 `/` 开头。**
   未声明 path 时 auto_route 用 route name（PascalCase，如 `Atlas`）作路径，`/atlas` 深链与 `/galaxy` 重定向都会失配。回归测试：`apps/mobile/test/router_paths_test.dart`、`apps/desktop/test/router_paths_test.dart`。
4. **`MainShell` 里 `AutoTabsRouter.routes` 的顺序必须与 `router.dart` 中 `children` 的顺序严格一致**（Today / Atlas / Read / Practice / Me）。顺序错位会让点击第 N 个 tab 跳到另一个页面，且 desktop 侧边栏高亮跟着错。
5. **跨 tab 跳转用 `TabsRouter.setActiveIndex` + 显式请求传筛选，不要按 path push。**
   `pushPath('/atlas')` 匹配到的顶层链是 `[MainShell(children: Atlas)]`，会给根栈再压一层新的 `MainShell`（重复 shell、返回键回到旧 shell）。
   `navigatePath` 只能救第一次：图鉴 tab 的 page key 随 query 变化，第二次起 `_navigateAll` 找不到同 key 页面会静默不跳（实测连续点两个话题只有第一个生效）。
   因此统一走 `feature_today` 的 `openAtlasTab(context, topic/level/view)`：`setActiveIndex(1)` 切页 + `atlasNavRequestProvider` 把筛选交给 `AtlasPage`（按 `seq` 去重，数据未就绪时挂起、到货后应用）。
6. **顶层深链路径一律小写**，路径参数用 `:id` / `:chapter`；页面内部跳转优先用 `PageRouteInfo` + args（`BookDetailRoute(bookId: ...)`），只有带 query 的页面内状态（图鉴筛选）才用 `pushPath` 字符串。
7. **深链不能依赖 args。** 每个可深链页面的 `PageInfo.builder` 必须能从 `data.params` / `data.queryParams` 回填参数（参见 `BookDetailRoute` / `ChapterRoute` 的 `orElse`）。
8. **不要在 `Navigator.pop` 之后继续 `setState`**；`await push` 返回后先判 `context.mounted`（`TodayPage._openLearn` 是正确示例）。

## 4. tab 状态保持规则

- tab 当前索引由 `AutoTabsRouter` 的嵌套路由控制器持有。只要根 router/delegate 不换实例、`MainShell` 的 Element 不被销毁，切主题/切词库/改每日新词都不会把索引打回 0。
- 每个 tab 的页面滚动位置依赖 `ScrollPosition` 存活；不要给 tab 页面加随 settings 变化的 `key`（例如 `ValueKey(theme)`），否则会强制重建 State 并丢滚动位置。
- `/learn`、`/books*` 是根栈上的页面，push 时覆盖 `MainShell`（mobile 底栏隐藏、desktop 侧栏隐藏），pop 后回到 push 前的 tab 与滚动位置——前提同上：delegate 没有被替换。
- 设置写入路径统一是 `ProgressStore.saveSettings(...)` + `ref.invalidate(appSettingsProvider)`；不要为了「避免重建」改成手动 `setState` 同步主题，否则 provider 缓存会与磁盘不一致。

## 5. 已踩过的坑

| 现象 | 根因 | 修法 |
| --- | --- | --- |
| 在任意页面切主题 / 切词库 / 改每日新词，整个应用像重启：回到初始 tab、导航栈清空、练习中断 | `app.dart` 里 `routerConfig: AppRouter().config()`：每次 settings 变更重建 `WordAtlasApp` 都会 new router → new（空）delegate → `Router.didUpdateWidget` 用空配置重建 Navigator | router 改为 `appRouterProvider` 单例，`app.dart` 用同一实例的 `.config()` |
| `/atlas`、`/galaxy` 深链落到 shell 根节点 | 主 tab 子路由未声明 `path`，auto_route 用 PascalCase route name 当路径 | 子路由显式 `path: 'atlas'`（小写、无前导 `/`） |
| `/books/xx` 打开书架而不是详情 | `/books` 未加 `fullMatch` | `/books` 与 `/books/:id` 均声明 `fullMatch: true` |
| 点击 topic/级别磁贴后侧栏或底栏「多了一层」 | `feature_today` 用 `pushPath('/atlas?...')` 跳到 tab 子路由，根栈被压入第二个 `MainShell` | 已修复：统一走 `openAtlasTab`（`setActiveIndex(1)` + `atlasNavRequestProvider`），回归见 `feature_today/test/atlas_tab_navigation_test.dart` |
| 从今日跳到图鉴后，按一次返回回不到今日 | shell 的 `AutoTabsRouter` 没设 `homeIndex`（默认 -1，禁用回首页语义），非 0 tab 的返回被转交父路由 | `MainShell` 设 `homeIndex: 0`：非首页 tab 先回「今日」，再按一次才交给系统 |
| 点 tab 跳到别的模块 | `AutoTabsRouter.routes` 与 `router.dart` children 顺序不一致 | 两端顺序固定为 Today/Atlas/Read/Practice/Me，测试锁定 |

## 6. 已知问题（本文记录，代码未改）

1. `packages/feature_books`、`packages/feature_reading` 的页面内跳转仍用 `Navigator.of(context).push(MaterialPageRoute(...))`（`books_page.dart:267`、`chapter_page.dart:158/929`、`reading_page.dart:319`）。行为上可用（返回键/动画正常），但 URL 不随页面变化，深链与页面栈不同源。迁移方向是改用 `context.router.push(BookDetailRoute(...))` 等 `PageRouteInfo`（会牵动返回键语义，单独排期）。
2. `ArticleRoute` 注册在根表但没有 path，也没有调用点；`ArticlePage` 目前只由 `Navigator.push` 打开。`PageInfo.builder` 已加 `orElse`，可从 `id` 路径参数/query 回填，避免未来接深链时抛未捕获异常；若要做「短文深链」，还需新增 `/article/:id`。

## 7. 回归测试清单

| 文件 | 覆盖 |
| --- | --- |
| `apps/desktop/test/router_stability_test.dart` | router/delegate 单例、`/me` 改设置保持 tab 与滚动、`/learn` 改设置不弹栈、今日→图鉴不压栈 + 一次返回、深链与重定向、路由黄金表 |
| `apps/mobile/test/router_stability_test.dart` | 同上（mobile shell） |
| `packages/feature_today/test/atlas_tab_navigation_test.dart` | `openAtlasTab` 不压栈（pageCount 恒 1）、多次跳转筛选逐次生效、`?view=galaxy`/`?level=` 生效、返回一次回今日 |
| `apps/desktop/test/router_paths_test.dart`、`apps/mobile/test/router_paths_test.dart` | 各深链 matcher 级契约 |
| `apps/desktop/test/app_shell_smoke_test.dart` | 五个 tab、文章页、`/learn` 进出 |

路由表黄金表两端各写一份、内容必须一致：一端改了路径而另一端没改，会有一端测试失败。这是刻意的冗余，用来发现 desktop/mobile 路由漂移。
