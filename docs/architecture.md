# 架构说明

## 项目定位

「词光 · Word Atlas Plus」是基于开源词光（IELTS 约 7298 词、插画、英美发音、FSRS 间隔复习）的模块化跨平台 Flutter 重构：

- 一个 Dart pub workspace + Melos monorepo：`packages/*` 放可复用包，`apps/*` 放平台宿主。
- 业务 UI 与逻辑全部落在 package 中；`apps/mobile`（iOS / Android）与 `apps/desktop`（macOS / Windows）只提供平台入口、依赖注入初始化、路由聚合和响应式外壳。
- 词库数据来自公开静态 JSON 服务，学习进度只存本地（可导出/导入 JSON 备份）。

> **产品对齐状态**：当前实现以开源基础版（`reference/word-atlas`）为蓝本。对线上产品 `https://0xlei.tech/words` 的一手调研（见 [research/](research/)）发现线上已独立迭代出当前实现的模块之外的新功能，规划中的演进方向见 [功能开发任务总表](development-roadmap.md)。

### 线上产品版图 vs 当前实现（调研结论速览）

线上导航为「今日 / 图鉴 / **书房** / 练习 / 我的」五项，异步 chunk 还包括 `Learn`、`ReadingPage`、`About` 等。与开源基础版/当前 Flutter 实现的关键差异：

| 模块 | 线上 | 当前实现 | 结论 |
| --- | --- | --- | --- |
| 今日 / 学习 / 图鉴 / 练习 / 我的 | 有 | 有 | 功能细节有差异，逐项见调研文档 |
| **书房 Books** | 有（文学名著分级阅读器：书架、章节、中英对照、点词查义、逐句朗读、阅读设置） | **无** | 全新模块，数据接口 `books/index.json` 已验证公开可得 |
| **阅读 Reading** | 有（词光短文 + T/F/NG 判断题，明确不计入单词复习进度） | **无** | 全新模块，数据接口待确认 |
| 星图 Galaxy | 无独立导航（开源仓库有 WebGL 星图） | 有独立 Tab（CustomPaint，仅点击拾取） | 当前多余项，去留待产品决策 |
| 进度模型 | `progress.drills` 统一记录 read/打字练习（`{n,c,last}`） | 仅 `typing: List<TypingRound>`，无 `drills` | 新增 Reading/Books 需扩展 `Progress` 字段，保持备份兼容 |

详细调研、模块内部架构设计与任务拆分见 `docs/research/{today-learn,atlas-books,practice-reading,me-galaxy}.md`。

## 分层与依赖方向

> 下图中箭头 `A → B` 表示 A 的 `pubspec.yaml` 依赖 B。各 feature 对 `core/network/storage/localization/ui_kit` 的重复直连已省略，完整依赖见各包 `pubspec.yaml`。

```mermaid
flowchart TD
  subgraph Domain["领域层（纯 Dart）"]
    core["word_atlas_core<br/>模型 / FSRS-6 / 端口 / 会话服务"]
  end
  subgraph Infra["基础设施层"]
    network["word_atlas_network<br/>Dio + Retrofit"]
    storage["word_atlas_storage<br/>SharedPreferences"]
    localization["word_atlas_localization<br/>slang 中英文"]
  end
  subgraph SharedUI["共享 UI 层"]
    uikit["word_atlas_ui_kit<br/>主题 / 布局 / 组件 / Providers / locator"]
  end
  subgraph Features["业务模块"]
    atlas["feature_atlas<br/>词库图鉴"]
    today["feature_today<br/>今日计划"]
    learn["feature_learn<br/>学习会话"]
    practice["feature_practice<br/>打字练习"]
    galaxy["feature_galaxy<br/>词汇星图"]
    me["feature_me<br/>我的 / 设置"]
  end
  subgraph Hosts["宿主 App"]
    mobile["apps/mobile<br/>iOS / Android"]
    desktop["apps/desktop<br/>macOS / Windows"]
  end

  network --> core
  storage --> core
  uikit --> core
  uikit --> network
  uikit --> localization

  atlas --> core
  today --> atlas
  today --> learn
  learn --> atlas
  practice --> atlas
  galaxy --> atlas
  galaxy --> learn
  me --> uikit

  mobile --> today
  mobile --> atlas
  mobile --> learn
  mobile --> practice
  mobile --> galaxy
  mobile --> me
  desktop --> today
  desktop --> atlas
  desktop --> learn
  desktop --> practice
  desktop --> galaxy
  desktop --> me
```

依赖规则：**只能自下而上依赖**。领域层不依赖 Flutter；基础设施实现领域端口；`ui_kit` 消费基础设施与领域；feature 之间只允许 `today/learn/practice/galaxy → atlas`、`today/galaxy → learn` 这类明确业务依赖；宿主依赖所有 feature。

## 各 package 职责与关键文件

| 包 | 职责 | 关键文件 |
| --- | --- | --- |
| `packages/core` | 纯 Dart 领域层：freezed 模型、FSRS-6 调度器、`AtlasSource`/`ProgressStore` 端口、学习会话规则 | `lib/core.dart`（桶文件）、`lib/src/domain/atlas.dart`、`lib/src/domain/progress.dart`、`lib/src/fsrs/fsrs.dart`、`lib/src/ports.dart`、`lib/src/study/session.dart`、`lib/src/study/text_util.dart` |
| `packages/network` | Retrofit/Dio 客户端、静态 JSON 词库数据源、索引与分块缓存 | `lib/network.dart`、`lib/src/api/atlas_api.dart`、`lib/src/dto/index_dto.dart`、`lib/src/impl/remote_atlas_source.dart`、`lib/src/di/network_module.dart` |
| `packages/storage` | `shared_preferences` 进度/设置持久化、JSON 备份导入导出 | `lib/storage.dart`、`lib/src/local_progress_store.dart` |
| `packages/localization` | slang 中英文词条与生成代码 | `slang.yaml`、`lib/i18n/zh.json`、`lib/i18n/en.json`、`lib/localization.dart`（导出 `strings.g.dart`） |
| `packages/ui_kit` | 夜空蓝/暖金设计系统、响应式断点、通用组件、共享 `GetIt` 容器与 Riverpod providers | `lib/ui_kit.dart`、`lib/src/theme/app_theme.dart`、`lib/src/layout/responsive.dart`、`lib/src/widgets/word_tile.dart`、`lib/src/widgets/audio_bar.dart`、`lib/src/state/app_providers.dart`、`lib/src/di/locator.dart` |
| `packages/feature_atlas` | 词库检索/筛选、词条详情、图片与发音入口 | `lib/feature_atlas.dart`、`lib/src/atlas_controller.dart`、`lib/src/atlas_page.dart`、`lib/src/word_detail_sheet.dart` |
| `packages/feature_today` | 今日计划（到期复习 + 新词）、连续天数、续学入口 | `lib/feature_today.dart`、`lib/src/today_controller.dart`、`lib/src/today_page.dart` |
| `packages/feature_learn` | 学习会话：intro/quiz 步骤、答题与提示、评分、重试、断点续学 | `lib/feature_learn.dart`、`lib/src/learn_controller.dart`、`lib/src/learn_page.dart`、`lib/src/pending_learn_ids.dart` |
| `packages/feature_practice` | 打字练习（单词/例句/听写），WPM 与正确率记录，不改记忆状态 | `lib/feature_practice.dart`、`lib/src/practice_controller.dart`、`lib/src/practice_page.dart` |
| `packages/feature_galaxy` | 按话题生成星座坐标，展示未学/学习中/已掌握分布 | `lib/feature_galaxy.dart`、`lib/src/galaxy_controller.dart`、`lib/src/galaxy_page.dart` |
| `packages/feature_me` | 统计与设置：主题、口音、每日新词、目标记忆率、环境音、备份导入导出；可独立运行 | `lib/feature_me.dart`、`lib/src/me_controller.dart`、`lib/src/me_page.dart`、`lib/main_standalone.dart`、`lib/src/di_standalone.dart` |
| `apps/mobile`、`apps/desktop` | 平台入口与外壳：DI 初始化、主题、翻译、路由、底部导航/NavigationRail | `lib/main.dart`、`lib/src/app.dart`、`lib/src/di.dart`、`lib/src/router.dart`、`lib/src/routes.dart`、`lib/src/shell.dart`（`router.gr.dart` 为生成文件） |

每个包的 `lib/<package>.dart` 是公开 API 桶文件，只导出需要跨包访问的类型；内部实现放在 `lib/src/` 下。

## 宿主 App 如何聚合路由与 DI

两个宿主共享同一套路由与 DI 聚合方式（`router.dart` / `routes.dart` / `di.dart` 结构一致），但外壳 `shell.dart` 按平台分化：**PC 为常驻可折叠 Sidebar（`_DesktopSidebar`），移动端为底部 `NavigationBar` tabbar**；`app.dart` 移动端另有 `AnnotatedRegion<SystemUiOverlayStyle>` 状态栏适配。具体见 [platform-adaptation.md](platform-adaptation.md)。生成的 `router.gr.dart` 中 import 的 package 名不同（`word_atlas_mobile` / `word_atlas_desktop`）。

1. **DI 初始化**（`apps/*/lib/main.dart` → `src/di.dart`）：
   `WidgetsFlutterBinding.ensureInitialized()` → `configureDependencies()`（内部调用 `appLocator.init()`，实现来自生成的 `di.config.dart`）→ `appLocator<LocalProgressStore>().initialize()` 读取 SharedPreferences → `runApp(const ProviderScope(child: WordAtlasApp()))`。
   `appLocator` 定义在 `ui_kit/lib/src/di/locator.dart`，是全应用共享的 `GetIt.instance`；`injectable` 通过 `@LazySingleton(as: AtlasSource/ProgressStore)` 与 `@module NetworkModule` 注册实现。
2. **主题与国际化**（`src/app.dart`）：`ref.watch(appSettingsProvider)` 决定 `ThemeMode`（`system/light/dark`），外层包 `TranslationProvider`，`MaterialApp.router` 使用 `AppRouter().config()`。
3. **路由聚合**（`src/router.dart` + `src/routes.dart`）：`@AutoRouterConfig` 的 `AppRouter` 继承 `RootStackRouter`；`MainRoute` 是初始壳路由，子路由为 `TodayRoute / AtlasRoute / GalaxyRoute / PracticeRoute / MeRoute`；`LearnRoute` 作为独立全屏路由。由于 auto_route 生成器不扫描依赖包中的 `@RoutePage()`，宿主在 `routes.dart` 显式定义 `PageRouteInfo` 子类，把各 feature 的 Page 包装成 `PageInfo`。
4. **外壳**（`src/shell.dart`）：`AutoTabsRouter` 管理 5 个 Tab；两端按平台分化——桌面 `_DesktopSidebar`（展开 220px / 折叠 72px，键盘 Alt/⌘/Ctrl+1~5 切页、Ctrl/⌘+B 折叠，窄屏强制折叠）；移动端 `NavigationBar`（标签常显、64px 热区、安全区由内置 `SafeArea` 处理）。`Responsive` 断点 compact < 600 / medium < 1000 仅用于桌面折叠判定与内容宽度约束。业务页面本身不区分平台。

## feature_me 如何独立运行

- `packages/feature_me` 自带 `android/ ios/ macos/ windows/` 平台目录和独立入口 `lib/main_standalone.dart`。
- 入口调用 `configureStandalone()`（`lib/src/di_standalone.dart`，同样是 `@InjectableInit()` + `appLocator.init()`，生成 `di_standalone.config.dart`），再 `LocalProgressStore.initialize()`，最后启动 `MeStandaloneApp`（`ProviderScope` → `TranslationProvider` → `MaterialApp(home: MePage())`）。
- 运行方式：`melos run run:me`，或在 `packages/feature_me` 下执行 `/Users/lee/fvm/versions/3.47.8/bin/flutter run -t lib/main_standalone.dart`。
- 作为宿主 Tab 时不需要 standalone 入口：`MePage` 上的 `@RoutePage()` 由宿主的 `MeRoute` 显式包装。

## 数据流

```mermaid
sequenceDiagram
  participant H as 宿主 main()
  participant G as appLocator (getIt)
  participant S as LocalProgressStore
  participant A as RemoteAtlasSource
  participant C as Today / Learn Controller
  participant F as FsrsScheduler

  H->>G: configureDependencies() → di.config.dart
  H->>S: initialize() 读取 SharedPreferences
  C->>A: loadIndex() / loadWordRefs() / loadChunk(n)
  A-->>C: AtlasInfo / List<WordRef> / List<WordEntry>
  C->>C: StudySessionService.todayPlan() / buildSession()
  C->>F: gradeFor() / review(prev, grade, now)
  F-->>C: CardState(due, s, d, ...)
  C->>S: saveProgress(progress.copyWith(cards/days/session/...))
```

- **词库加载**：`RemoteAtlasSource.loadIndex()` 拉取 `atlas/index.json` 并缓存；`loadWordRefs()` 把紧凑 `words` 行转成 `WordRef`（含顺序 `order`）；`loadChunk(n)` 按 `order ~/ chunk` 拉取并缓存完整词条。图片/音频 URL 按 `MediaFlag` 位标记拼出，不落库。
- **学习**：`StudySessionService.todayPlan()` 用 `due <= now` 选到期词，用 `dailyNew - 今日已学` 算新词数；`buildSession()` 先复习，再把新词按 5 个一组「intro → 乱序 quiz」。题型由词状态、图片位和 `spell` 设置决定。
- **评分与调度**：每轮只有首次作答调用 `FsrsScheduler.review()`（Again/Hard/Good/Easy = 1/2/3/4），得到新的稳定度/难度与 `due`；答错会在后续插入换题型重试（最多 2 次），重试不重复评分。
- **持久化**：`LearnController` 把 `CardState`、`DayStat`、`mistakes`、`ActiveSession` 写回 `Progress` 并调用 `ProgressStore.saveProgress()`。会话完成时用 `sessionStats()` 精确回写当日统计，避免恢复会话时重复计数。打字练习只写 `TypingRound`，不改卡片。

## 技术选型落点

| 技术 | 用在哪里 | 生成物 / 说明 |
| --- | --- | --- |
| `injectable` + `get_it` | `network/storage/ui_kit/feature_me` 的 `@LazySingleton`/`@module`；宿主 `@InjectableInit()` 生成 `di.config.dart` | 共享容器是 `ui_kit` 的 `appLocator = GetIt.instance`；`Riverpod` 只负责消费与缓存 |
| `retrofit` + `dio` | `packages/network/lib/src/api/atlas_api.dart` 的 `@RestApi`/`@GET`；`network_module.dart` 配置 `Dio` | 生成 `atlas_api.g.dart`（Retrofit 10 用 `.g.dart`，不是 `.retrofit.dart`） |
| `freezed` + `json_serializable` | `core` 领域模型、`network` DTO、各 feature 状态类 | 生成 `*.freezed.dart` 与 `*.g.dart`；freezed 4 写法为 `abstract class ... with _$X` |
| `riverpod` + `riverpod_generator` | `ui_kit/src/state/app_providers.dart` 的 `atlasSourceProvider`/`progressStoreProvider`/`fsrsSchedulerProvider` 等；各 feature controller 用 `@riverpod` | 生成 `*.g.dart`；UI 用 `ConsumerWidget`/`WidgetRef` 消费 |
| `auto_route` + generator | 宿主 `src/router.dart`（`@AutoRouterConfig`）与 `src/routes.dart`（显式 `PageRouteInfo`） | 生成 `router.gr.dart`；feature 页面用 `@RoutePage()`，跨包不依赖自动扫描 |
| `slang` | `packages/localization/lib/i18n/{zh,en}.json`；`slang.yaml` 指定 `base_locale: zh` | 生成 `strings.g.dart`；用 CLI `/Users/lee/fvm/versions/3.47.8/bin/dart run slang`，不走 build_runner |
| `build_runner` | 除 slang 外的所有代码生成（freezed / json_serializable / retrofit / injectable / riverpod / auto_route） | 版本锁定见 [configuration.md](configuration.md) |
| `melos` | 根 `melos.yaml` 统一 bootstrap / generate / analyze / test / run:me / build:* | 脚本清单见 [configuration.md](configuration.md) |
