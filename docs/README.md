# Word Atlas Plus 文档

## 文档索引

- [architecture.md](architecture.md)：项目定位、分层与依赖图、各包职责、宿主路由/DI 聚合、feature_me 独立运行、数据流与技术选型落点。
- [configuration.md](configuration.md)：FVM/SDK 版本（含 Windows 平台环境）、Melos 脚本、代码生成命令与版本锁定、git submodule 与跨副本/跨平台工作副本约定、`AppSettings` 全部开关、FSRS 参数、API 与数据源说明。
- [platform-adaptation.md](platform-adaptation.md)：参考 Web 的响应式发现、PC Sidebar / 移动 tabbar 的平台决策与理由、两端 shell 实现位置、断点/安全区/全屏学习/键盘与手势差异、平台特定操作清单。
- [verification.md](verification.md)：跨包集成验证运行方式、2026-12-01 P1 批次测试矩阵、路由深链修复与授权闸门验证。
- [recovery-snapshot.md](recovery-snapshot.md)：跨卸载进度恢复——用户 Documents 下隐藏目录 `.word-atlas/` 的影子快照、缓存根迁移、恢复触发规则、桌面/移动平台边界与验收清单。
- [release.md](release.md)：GitHub Actions Release 流程、三平台产物矩阵、签名 secrets、自动生成新增内容/问题修复说明与产物校验。
- [licensing/README.md](licensing/README.md)：**版权授权链**——权利拆解、分发矩阵（内部/内测/上架/Web）、上线前检查清单；与 `ContentPolicy` 代码闸门对应。

### 线上产品调研与开发路线（针对 0xlei.tech/words 一手取证）

- [development-roadmap.md](development-roadmap.md)：**总表**——线上 vs 当前的结构性差距、88 项任务分阶段交付路线、跨模块依赖链、决策与风险。
- [decisions/README.md](decisions/README.md)：**决策汇总**——D1 状态并入 Progress、D2 默认自动评分+专家模式、D3 星图并入图鉴（含一版三步方案）、版权合规结论（含《小王子》"原创占位"误判更正）。子文档：[d1-storage](decisions/d1-storage.md) / [d2-rating](decisions/d2-rating.md) / [d3-galaxy-merge](decisions/d3-galaxy-merge.md) / [licensing](decisions/licensing.md)。
- [research/today-learn.md](research/today-learn.md)：今日 + 学习会话（TL-01~28）。
- [research/atlas-books.md](research/atlas-books.md)：图鉴 + 书房全新模块（AT-01~06 / BK-01~21，含数据 schema 与从零开发规格）。
- [research/practice-reading.md](research/practice-reading.md)：练习 + 阅读全新模块（R1~9 / P1~4，含 T/F/NG 判定与 drills 记录）。
- [research/me-galaxy.md](research/me-galaxy.md)：我的 + 星图 + 导航改造（ME-01~12 / NAV-01~02 / GAL-01~05）。

## 快速上手

以下命令均在仓库根目录执行。项目固定 Flutter 3.47.8 / Dart 3.13.7（`.fvmrc`），`melos.yaml` 脚本统一调用 PATH 上的 `flutter` / `dart`，跨平台通用：macOS 先 `export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH`（本环境 `fvm` 包装命令不可用）；Windows PATH 直接可用。Windows 用法详见 [configuration.md](configuration.md#windows-平台)。

**参考仓库**：线上开源参考仓库（React/Vite SPA）位于 `reference/word-atlas/`（git submodule，固定到指定 commit），路径保持不变、文档中的引用继续有效。首次克隆用 `git clone --recurse-submodules`；已有副本先初始化（详见 [configuration.md](configuration.md#git-submodule-与参考仓库)）：

```bash
git submodule update --init --recursive   # 初始化并拉取 submodule
```

```bash
melos run bootstrap        # = flutter pub get + melos run generate
```

单独生成代码 / 分析 / 测试：

```bash
melos run generate         # 全包 build_runner，再对 localization 跑 dart run slang
melos run analyze          # dart analyze
melos run test             # dart test
```

运行与构建：

```bash
# 移动端：在 apps/mobile 下
flutter run
melos run build:mobile     # 打 Android release APK

# 桌面端：在 apps/desktop 下（macOS 用 macos，Windows 用 windows）
flutter run -d macos
melos run build:desktop    # macOS debug App（规避 release AOT 工具链问题）
melos run build:windows    # Windows debug 桌面应用
melos run build:web        # Web 构建

# 「我的」模块独立运行
melos run run:me
# 或：cd packages/feature_me && flutter run -t lib/main_standalone.dart
```

只跑核心算法测试：

```bash
cd packages/core && flutter test
```

## 注意事项

- 不要直接用系统默认 Flutter（3.41.4 / Dart 3.11.1），也不要用本机不可用的 `fvm` 包装命令；保证 PATH 指向 3.47.8（macOS 先 `export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH`，Windows 直接可用）。版本细节见 [configuration.md](configuration.md#sdk-与版本)。
- 代码生成有两类：`build_runner`（freezed / retrofit / injectable / riverpod / auto_route）与 slang CLI（`dart run slang`），不要混用。
- **分发构建与书房内容**：release/AOT 构建默认关闭远程书籍正文与音频（授权闸门）。仅在授权文件齐备后追加 `--dart-define=CONTENT_LICENSE=granted`，详见 [licensing/preflight-checklist.md](licensing/preflight-checklist.md)。
- 新增主 tab 时必须在 `apps/{mobile,desktop}/lib/src/router.dart` 给 `MainShell` 子路由显式声明小写 `path`（如 `path: 'atlas'`），否则深链与 `RedirectRoute` 会因 PascalCase 默认路径失效；`apps/mobile/test/router_paths_test.dart` 是契约回归。
- `*.freezed.dart`、`*.g.dart`、`router.gr.dart`、`di*.config.dart`、`strings.g.dart` 都是生成文件，不要手改。
- 已知环境限制（2026-12-01）：macOS debug 构建正常；release AOT 受 Flutter 3.47.8 + Xcode 27 工具链影响失败（属环境问题而非代码问题），因此 `build:desktop` 脚本使用 `--debug`。
