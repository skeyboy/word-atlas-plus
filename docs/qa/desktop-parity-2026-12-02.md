# Desktop 端业务进度与 mobile 对齐（P1）— 2026-12-02

范围：`apps/desktop`（宿主层 + 测试）。未改动 `packages/**`、`apps/mobile/**`、任何 pubspec；未 commit。

## 一、两端宿主层对比结果

| 文件 | 结论 |
|---|---|
| `routes.dart` | 逐行一致 |
| `router.dart` | 逐行一致（MainShell 子路由小写 path、`/learn` 顶层、`/galaxy` 重定向均相同） |
| `router.gr.dart` | 仅生成包名差异（`word_atlas_mobile` vs `word_atlas_desktop`），预期 |
| `shell.dart` | 预期平台差异：desktop 用 `_DesktopSidebar`（可折叠 + Ctrl/⌘+数字切 tab），mobile 用 `NavigationBar`；AutoTabsRouter 的 5 个 tab 顺序完全一致 |
| `app.dart` | desktop 无状态栏/导航栏 AnnotatedRegion 处理（桌面无此概念），其余一致 |
| `di.dart` | 见下 |
| pubspec | dependencies/dev_dependencies 逐行一致，desktop 无缺依赖 |

### `@InjectableInit(rootDir: '../..')` 差异判定

desktop 原为 `@InjectableInit()`，mobile 为 `@InjectableInit(rootDir: '../..')`。
对比两端 `di.config.dart`：**生成物逐行一致且均为空注册**（initable 扫描不到依赖包内的注解，所有跨包依赖都靠 di.dart 显式注册）。即该注解差异**不造成 desktop DI 生成物缺失**。

修复：已将 desktop 注解对齐为 `@InjectableInit(rootDir: '../..')` 并重跑 build_runner 验证——`di.config.dart` 生成结果无变化，行为等价，仅消除两端配置漂移。

## 二、改动文件

- `apps/desktop/lib/src/di.dart` — 注解对齐 mobile（`rootDir: '../..'`），补一行说明注释。
- `apps/desktop/test/router_paths_test.dart` — **新增**，逐条镜像 mobile 的 5 条深链契约。
- `apps/desktop/test/di_smoke_test.dart` — 增强到与 mobile 同等：补 `Dio`/`AtlasApi`/`BooksApi`/`ReadingApi`/`LocalAtlasSource`/`BooksAssetCache`/`BookOfflineManager` 注册断言、`imageUrl('w1')`/`coverUrl('b1', thumb:true)` URL 构造断言、Dio baseUrl/timeout 校验；保留原类型断言（`same(LocalProgressStore)`、`RemoteAtlasSource`/`CachedBooksSource`/`RemoteReadingSource`）、真实初始化链路与二次调用幂等。
- `apps/desktop/test/app_shell_smoke_test.dart` — **新增**，widget 级 App 冒烟（替代 GUI 冒烟，见第四节）。

## 三、测试 / 构建 / 分析结果

| 命令 | 结果 |
|---|---|
| `flutter analyze --no-pub apps/desktop` | No issues found |
| `DART_HOOKS_DISABLED=1 flutter test --no-pub`（apps/desktop） | **14/14 通过**（router 5 + DI 4 + widget 冒烟 4 + 变体表 1） |
| `flutter build macos --debug --no-pub` | ✅ Built `word_atlas_desktop.app`（仅 CocoaPods Metal 工具链搜索路径 warning，与本仓库无关） |

router_paths_test 5 条契约（与 mobile 同路径同断言）：`/atlas?view=galaxy`、`/galaxy`→`/atlas?view=galaxy` 重定向、`/read|/practice|/me` 子路由、`/learn` 顶层、`/atlas?level=B1` — 全部可达。

## 四、GUI 冒烟说明（诚实记录）

已将 debug app 启动成功（进程在跑、窗口存在），但本机 macOS **辅助功能 / 屏幕录制权限未授权**，无用户在场无法完成授权弹窗，截图与点击均被系统拒绝。因此**没有执行也未能确认任何真实 GUI 操作**，未把 GUI 验证写成通过。

替代方案：新增 `app_shell_smoke_test.dart`（widget 测试，网络端口用测试内假数据源替换，避免真实网络；业务页面本身即共享包的真实实现）：

- App 启动渲染 MainShell，5 个导航项（今日/图鉴/书房/练习/我的）齐备；
- 书房 tab：ReadingPage 渲染，「短文 / 原版书」双 Tab 存在，短文列表条目出现，点击进入 ArticlePage（文章页标题断言通过；正文按词分 token 渲染，不做整句断言）；
- 图鉴 / 我的 tab：AtlasPage / MePage 渲染；
- `/learn` 顶层全屏路由 push/pop 可达；
- `kPracticeVariantPairs.length >= 395`：**Practice 变体表随共享包在 desktop 生效**。

## 五、Reading / Practice 复用验证

- **Reading（R4–R9）**：desktop 与 mobile 共享 `feature_reading`（页面/控制器/解析完全同源）。widget 冒烟证明 desktop 可进入 `/read` 短文列表与文章页；R4–R9 文章数据来自共享 network 包（`ReadingApi`/`RemoteReadingSource`），desktop 注册链路由 di_smoke_test 断言（`ReadingApi`、`RemoteReadingSource` 均注册且类型正确）。
- **Practice 395 条变体表**：`feature_practice` 的 `kPracticeVariantPairs` 在 desktop 测试环境直接断言 ≥395 条，证实复用同包即生效（该表本身的词条质量由 `packages/feature_practice/test/practice_judge_test.dart` 保证）。

## 六、packages 层缺口与处理

1. **`feature_practice` 的 `PracticePage.initState` 使用 `ref.listen`（practice_page.dart:53）**：riverpod 3.5 在 debug 断言「listen 只能在 build 中调用」，**任何首次挂载都会抛断言**（隔离 pump 与 tab 切换路径均已复现）。release 下断言关闭可运行，但偏好在异步加载完成后同步的监听实际失效。desktop 冒烟因此无法在 widget 测试中泵起 PracticePage（/practice 路由可达性由 router_paths_test 覆盖）。mobile 无 widget 测试覆盖该页，故此前未暴露。**已修复：监听移入 `build()`；desktop widget 冒烟已扩展为同时泵起 PracticePage，desktop 测试仍 14/14 通过。**
2. **`BooksPage`（feature_books）目前两端宿主都没有导航入口**：全仓 grep 仅 `BooksPage` 自身与 docs 引用；书房的「原版书」tab 在 `reading_page.dart:489` 是 WIP 占位。desktop 行为与 mobile 一致（同为占位），无对齐缺口，但原版书功能在两端都不可达，属产品层待办。

## 七、未覆盖项

- 真机 GUI 冒烟（五 tab 手工点击、Books 原版书阅读器）：因屏幕权限未授权未执行；已用 widget 级冒烟覆盖 shell/书房/图鉴/我的/练习/learn。
- `BookDetailRoute`/`ChapterRoute` 深链（需 BooksPage 入口，当前两端均不可达）。
- Windows 平台（仅验证 macOS 构建）。

## 八、数据边界声明

业务数据仍为**本机 SharedPreferences**（`word-atlas:settings`、`word-atlas:v2:<datasetId>` 等本地键），不涉及跨设备同步；测试全部使用 `SharedPreferences.setMockInitialValues`，不影响真实数据。
