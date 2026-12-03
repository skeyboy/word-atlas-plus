# 平台适配：PC Sidebar / 移动端 Tabbar

## 1. 参考 Web 应用的关键发现

参考实现位于 `reference/word-atlas/`（`src/App.tsx`、`src/styles/app.css`、`src/pages/Learn.tsx`、`src/galaxy/Galaxy.tsx`）。

| 主题 | Web 现状 |
| --- | --- |
| 断点 | `760px` 是顶栏 ↔ 底栏的分界（`max-width:759` 用 `.tabbar`，`min-width:760` 显示 `.topnav`、隐藏 `.tabbar`）；`640px` / `560px` 控制搜索框、卡片与弹层宽度；`900px` 进入宽屏栅格。 |
| 导航切换 | 同一套页面靠 CSS 媒体查询切换，`<header class="topbar">` 与 `<nav class="tabbar">` 同时存在、按宽度显隐；底栏用 `env(safe-area-inset-bottom)` 避让 Home Indicator。 |
| 学习沉浸 | `route.page === "learn"` 时 `focus=true`，根节点加 `is-focus`，顶栏、底栏、页脚全部卸载，`--tab` 归零；退出学习后恢复。 |
| 色板 token | CSS 变量 `--paper / --card / --ink / --line / --terra / --ochre / --sage / --sky / --plum / --glow`，`prefers-color-scheme: dark` 提供整套暗色映射；强调色为暖赤陶 + 金黄。 |
| 题型交互 | `meaning` 四选一释义；`listen` 先播英/美音再选；`picture` 看图选词；`spell` 输入英文（`src/lib/typing.ts` 统计 WPM / accuracy）。提示按钮降级 Hard，答错 Again，快速拼对 Easy。 |
| 星图手势 | Pointer Events 统一鼠标/触摸：拖拽平移、双指 pinch 缩放、滚轮缩放（阻止页面滚动）、点击拾取（鼠标 16px / 触摸 26px 命中半径）。 |

## 2. 本项目的平台决策

**PC = 常驻 Sidebar，移动端 = 底部 Tabbar。** 两端是两个独立 Flutter 入口（`apps/desktop`、`apps/mobile`），共用同一套 feature 页面与领域包，只有宿主外壳不同。

与 Web 不同的原因：

- Web 是"一份代码按窗口宽度变形"，断点切换带来顶栏/底栏两套 DOM；本项目是"两个产品形态共用业务内核"。PC 端强调信息密度、多任务与键盘效率，侧栏常驻且可折叠；移动端强调拇指可达与沉浸，底栏固定、学习时整体覆盖。
- 因此不按宽度在侧栏/底栏之间来回切换，而是**宿主决定导航范式**：桌面即使窄窗也保留可折叠侧栏（`compact` 时折叠为 72px 图标栏），移动端即使平板/横屏仍是 tabbar，仅约束内容宽度。
- 这是产品决策，不是对 Web 断点的机械复刻；共享的是色板 token、题型规则与数据流（`StudySessionService` / `FsrsScheduler`），不共享导航外壳。

## 3. 两端实现

### 3.1 外壳位置

| 端 | 文件 | 导航 |
| --- | --- | --- |
| PC | `apps/desktop/lib/src/shell.dart` | `_DesktopSidebar`：品牌头 → 分隔线 → 5 项导航 → 底部折叠工具；展开 220px / 折叠 72px，`AnimatedContainer` 过渡。内容区 `ContentWidth(maxWidth: 1440)`。 |
| 移动 | `apps/mobile/lib/src/shell.dart` | `NavigationBar`（5 个 `NavigationDestination`，`height:64`，`labelBehavior: alwaysShow`）；内容区 `ContentWidth(maxWidth: 900)`。 |

两端均通过 `AutoTabsRouter` 管理「今日 / 图鉴 / 书房 / 练习 / 我的」五个页签，路由聚合在 `apps/{desktop,mobile}/lib/src/routes.dart`、`router.dart`。原「星图」已并入图鉴的星图视图（`/galaxy` 重定向到 `/atlas?view=galaxy`）；「书房」内再分短文与原版书两个子 tab，书架内容由 `BooksView` 内嵌复用，独立深链为 `/books`、`/books/:id`、`/books/:id/chapter/:chapter`。

### 3.2 响应式断点

- `packages/ui_kit/lib/src/layout/responsive.dart`：`Breakpoints.compact = 600`、`medium = 1000`；`Responsive.of(context)` 返回 `compact / medium / expanded`，`Responsive` widget 按档位选择子树。
- PC 外壳用 `Responsive.of`：`compact` 自动折叠侧栏且禁用手动展开，其余宽度允许 `Ctrl/⌘+B` 折叠切换。
- 移动外壳不按断点切换导航，仅用 `ContentWidth` 防止宽屏拉伸。
- `ContentWidth(maxWidth: 900)` 同时是 Web `--gutter` / 卡片宽度的经验值，宽屏正文不会无限拉长。

### 3.3 安全区

- Web：`app.css` 中 `.tabbar { padding-bottom: calc(6px + env(safe-area-inset-bottom)) }`，`.app:not(.is-focus) { --tab: calc(64px + env(safe-area-inset-bottom)) }`。
- 移动：`NavigationBar` 内部已处理 `SafeArea`，外壳设置 `maintainBottomViewPadding: true` 读取 `viewPadding`，**不再额外叠加 padding**，避免安全区高度翻倍。`feature_learn/lib/src/learn_page.dart` 与 `feature_galaxy/lib/src/galaxy_page.dart` 的内容用 `SafeArea` 包裹。状态栏图标颜色由 `apps/mobile/lib/src/app.dart` 的 `AnnotatedRegion<SystemUiOverlayStyle>` 随主题（含 `ThemeMode.system`）切换。
- PC：桌面窗口无刘海/Home Indicator，无需安全区处理。

### 3.4 全屏学习路由

- 两端 `router.dart` 均把 `LearnRoute(path: '/learn')` 放在 `MainRoute` **之外**（根 stack 路由）。push 时整体覆盖 shell，底栏/侧栏随之隐藏，pop 后自动恢复，等价于 Web 的 `is-focus` 沉浸模式，且无需在外壳里写条件渲染。
- `packages/feature_learn/lib/src/learn_page.dart` 负责进度条、退出按钮、intro/quiz 阶段、`SafeArea` 与拼写输入框。

### 3.5 键盘快捷键 vs 触摸手势

| 能力 | PC（键盘） | 移动端（触摸） |
| --- | --- | --- |
| 切换页签 | `Alt/⌘/Ctrl + 1–5`（`FocusableActionDetector` + `_SelectTabIntent`） | 点击底部 `NavigationBar` 项 |
| 折叠侧栏 | `Ctrl/⌘+B` 或 `Alt+S`（`_ToggleSidebarIntent`） | 不适用（无侧栏） |
| 提交拼写答案 | `TextField` 回车提交（`onSubmitted` / `TextInputAction.done`） | 软键盘 done 键或"检查"按钮 |
| 词表/星图选择 | 鼠标点击 + Tooltip | 点击拾取；星图为 `GestureDetector.onTapUp`（未命中簇时取最近星点所属话题） |

> 差异提示：Web 星图支持拖拽平移、双指缩放与滚轮缩放（`Galaxy.tsx`），Flutter 端 `packages/feature_galaxy/lib/src/galaxy_page.dart` 目前只实现了点击拾取，尚未移植平移/缩放手势。若后续要对齐 Web 体验，应在 `feature_galaxy` 增加 `onScaleUpdate` / `onPanUpdate` 并复用 `galaxy_controller.dart` 的相机状态。

## 4. 平台特定操作清单

| 操作 | 代码位置 |
| --- | --- |
| PC 侧栏构建 / 折叠动画 | `apps/desktop/lib/src/shell.dart` → `_DesktopSidebar`、`_BrandHeader`、`_NavItem`、`_Footer` |
| PC 快捷键绑定 | `apps/desktop/lib/src/shell.dart` → `FocusableActionDetector.shortcuts`、`_SelectTabIntent`、`_ToggleSidebarIntent` |
| 移动底栏与安全区 | `apps/mobile/lib/src/shell.dart` → `bottomNavigationBar`、`maintainBottomViewPadding` |
| 移动状态栏图标 | `apps/mobile/lib/src/app.dart` → `AnnotatedRegion<SystemUiOverlayStyle>`（随 light/dark/system 切换） |
| 响应式档位 | `packages/ui_kit/lib/src/layout/responsive.dart` → `Breakpoints`、`Responsive`、`ContentWidth` |
| 全屏学习路由 | `apps/{desktop,mobile}/lib/src/router.dart` → `LearnRoute(path:'/learn')`；`packages/feature_learn/lib/src/learn_page.dart` |
| 拼写题输入/回车提交 | `packages/feature_learn/lib/src/learn_page.dart` → `_SpellInputState` |
| 练习页键盘焦点 | `packages/feature_practice/lib/src/practice_page.dart` → `FocusNode` / `requestFocus` |
| 星图点击拾取 | `packages/feature_galaxy/lib/src/galaxy_page.dart` → `GestureDetector.onTapUp` |
| 共享色板 token | `packages/ui_kit/lib/src/theme/app_theme.dart` → `AppColors`、`AppTheme`（`gold/paper/night` 对应 Web 的 `--ochre/--paper/--night`） |
