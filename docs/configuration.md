# 配置与开关

## SDK 与版本

| 项 | 值 | 说明 |
| --- | --- | --- |
| Flutter | **3.47.8** | 项目根 `.fvmrc` 固定；`melos.yaml` 脚本统一调用 PATH 上的 `flutter` / `dart` |
| Dart | **3.13.7** | 随上述 Flutter SDK 提供（`bin/cache/dart-sdk/version`） |
| workspace SDK 声明 | `sdk: ^3.11.0` | 根与各包 `pubspec.yaml` 的统一声明，实际解析使用 3.13.7 |

**为什么不用系统默认 Flutter**：本机系统默认 Flutter 3.41.4 / Dart 3.11.1，无法满足 `flutter_riverpod 3.5`、`cached_network_image 4` 等依赖的 SDK 要求（≥3.12）。因此项目在 `.fvmrc` 固定 3.47.8。`melos.yaml` 所有脚本不写绝对路径，统一调用 PATH 上的 `flutter` / `dart`——只要 PATH 指向 3.47.8 即可跨平台使用：

- **macOS**：先 `export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH`。注意本机 `fvm` 包装命令不可用（曾出现 kernel binary 版本不匹配）；且 `melos exec` 引导会用 PATH 默认 Dart 导致 `json_serializable` 约束失败，必须先导出正确 PATH。
- **Windows**：PATH 中的 Flutter 3.47.8 stable（`C:\Users\lee\Documents\developments\fvm\versions\stable\bin`）直接可用，无需额外导出。

换机器时只需保证 PATH 指向 3.47.8，无需修改 `melos.yaml`。

## Melos 脚本清单

来自根 `melos.yaml`（`packages: packages/*, apps/*`），下表列出脚本实际执行的命令（均调用 PATH 上的 `flutter` / `dart`，跨平台通用）：

| 命令 | 实际执行 | 作用 |
| --- | --- | --- |
| `melos run bootstrap` | `flutter pub get` → `melos run generate` | 拉依赖并生成全部代码 |
| `melos run generate` | `melos exec --fail-fast -- "dart run build_runner build"`，再 `melos exec --fail-fast --scope="word_atlas_localization" -- "dart run slang"` | 全包 build_runner + localization 的 slang CLI |
| `melos run analyze` | `melos exec --fail-fast -- "dart analyze"` | 逐包静态分析 |
| `melos run test` | `melos exec --fail-fast -- "dart test"` | 逐包测试 |
| `melos run run:me` | `flutter run -t lib/main_standalone.dart`（限定 `packages/feature_me`） | 独立运行「我的」模块 |
| `melos run build:mobile` | `flutter build apk --release`（限定 `apps/mobile`） | 打 Android release APK |
| `melos run build:desktop` | `flutter build macos --debug`（限定 `apps/desktop`） | 打 macOS debug App（规避 release AOT 工具链问题），仅 macOS |
| `melos run build:windows` | `flutter build windows --debug`（限定 `apps/desktop`） | 打 Windows debug 桌面应用，仅 Windows |
| `melos run build:web` | `flutter build web`（限定 `apps/mobile`） | 打 Web 目标 |

## CI Release

`v*` tag 或手动触发的 GitHub Actions `Release` 工作流负责构建 Windows / macOS / Android 附件并生成发布说明，详见 [release.md](release.md)。CI 不依赖本地 melos 脚本：先 `flutter pub get`，再按「slang → build_runner」顺序重建生成文件，随后 `flutter analyze --no-pub` 与逐包 `flutter test --no-pub`。Android Gradle wrapper 已纳入版本控制，确保新 checkout 可直接构建。

## Windows 平台

2026-12-01 起项目在 Windows 11 上开发/验证（详见 [verification.md §10](verification.md#10-2026-12-01-windows-批次验证w0w3平台首次落地--tl-30--书架离线包)）。

### 环境

| 项 | 值 |
| --- | --- |
| Flutter / Dart | 3.47.8 stable / 3.13.7，PATH 直接可用（`C:\Users\lee\Documents\developments\fvm\versions\stable\bin`） |
| 桌面构建 | Visual Studio Build Tools 2022（含 C++ 桌面开发负载） |
| Android | Android SDK 36 |
| melos | 不在全局 PATH 时用 `dart run melos …` 代替 `melos …`（根 `dev_dependencies` 已含 melos ^8.10.1） |

### melos 用法

```bash
dart run melos run analyze        # 或直接 dart run melos analyze
dart run melos run test
dart run melos run generate
dart run melos run build:windows  # Windows 桌面 debug 构建
dart run melos run build:web      # Web 构建
dart run melos run build:mobile   # Android APK
```

### 与 macOS 的差异点

- **build 目标**：macOS 用 `build:desktop`（`flutter build macos --debug`）；Windows 用 `build:windows`（`flutter build windows --debug`）；两端均可 `build:web` / `build:mobile`。
- **真机压测不可用**：Windows 侧无 iOS/macOS 真机与 Instruments，性能验证仅限 Android 真机/模拟器与桌面端。
- **PATH 差异**：macOS 需先 `export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH`；Windows 直接可用。

### 已知限制

- Meta+1–5 / Meta+B 等快捷键被 Windows 系统快捷键拦截（平台限制），桌面端请用 Ctrl 组合键，详见 [verification.md §10.2](verification.md#102-windows-桌面构建与适配w1)。
- Windows 下杀软可能短暂锁定刚读写的测试临时文件（已在 `storage` 测试中做重试处理，见 §10.1）。

## git submodule 与参考仓库

`reference/word-atlas/` 是线上开源参考仓库（React/Vite SPA），现以 **git submodule** 形式纳入主仓，固定在 `main` 分支的指定 commit：

| 项 | 值 |
| --- | --- |
| submodule 路径 | `reference/word-atlas/` |
| URL | `https://github.com/designfuchen/word-atlas.git` |
| 固定分支 / commit | `main` / `c7bc4eef9fd93a09e84be584044ec441bac0b47b` |
| 体积 | 约 1.4G（`public/` 654M、内部 `.git` 661M） |
| 子模块自身忽略项 | `node_modules/`、`dist/`、`.env*`、`output/`、`*.zip` 等（子模块内 `.gitignore`） |

此前该目录被根 `.gitignore` 的 `reference/` 整体忽略、从未纳入主仓版本管理；**submodule 化后路径保持不变**，因此 `docs/research/me-galaxy.md`、`docs/architecture.md`、`docs/platform-adaptation.md`、`docs/decisions/licensing.md` 中已有的 `reference/word-atlas/...` 引用继续有效，无需改写。

### 初始化与查看

```bash
# 首次克隆：连同子模块一起拉取（<主仓地址> 按实际来源替换）
git clone --recurse-submodules <主仓地址>

# 已有工作副本（或克隆时未带 --recurse-submodules）：初始化并拉取
git submodule update --init --recursive

# 查看当前登记的 commit（无前缀表示该子模块已初始化且与登记 commit 一致）
git submodule status
```

> 子模块约 1.4G 且含完整 Git 历史，`--recurse-submodules` 在共享盘/慢盘上耗时较长，首次克隆请预留时间。

### 更新与改动约定

- 主仓只记录一个 **gitlink**（`reference/word-atlas` 对应的 commit SHA），不跟踪子模块目录内的任何文件；URL 记录在根 `.gitmodules`，commit 记录在主仓索引的 gitlink 中。
- 更新 submodule（切到新的上游 commit）后，必须在主仓**显式提交该 gitlink 变更**（`git diff` 会显示 `Subproject commit ...`），否则其他副本仍停留在旧 commit。
- **不要在主仓直接修改 `reference/word-atlas/` 内的内容**：这类改动属于子模块自身仓库，主仓 `git status` 只会显示子模块 `-dirty` 或未跟踪提示，不会随主仓提交；需要改动应在子模块仓库内单独提交（或 fork 上游）。

## 跨副本 / 跨平台工作副本

项目在 Windows 本机、macOS 本机与 Parallels 共享盘之间多次切换工作副本，以下约定用于避免重复踩坑。

### 生成文件不入库，新副本必须重建

根 `.gitignore` 忽略全部生成文件（`*.g.dart` / `*.freezed.dart` / `di.config.dart` / `strings*.g.dart` 等，当前统计 **34 个**），`git ls-files` 中数量为 **0**。因此任何新工作副本、跨 Windows/macOS 切换后的副本，都必须**按顺序**先重建，再做分析/测试：

```bash
# 1) 重建 .dart_tool/package_config.json（离线，不联网）
flutter pub get --offline

# 2) localization 包：生成 strings*.g.dart（子 shell，不改变当前工作目录）
(cd packages/localization && dart run slang)

# 3) 各 codegen 包：生成 *.g.dart / *.freezed.dart / *.config.dart
#    在对应包目录下执行（或用 melos exec 逐包下发）
dart run build_runner build --delete-conflicting-outputs

# 之后才做静态分析与测试
dart run melos run analyze
dart run melos run test
```

- 跳过第 1 步直接 `flutter analyze --no-pub` 会报 **8488 个 URI 解析错误**（`package_config.json` 缺失）。
- `melos run generate` 的脚本顺序是先全包 build_runner、后 localization 的 slang，与上述三步顺序不同；日常增量生成可用它，跨副本首次重建请按上面顺序手动执行。
- `git archive HEAD` 导出的快照**不含生成文件**；在本机 NTFS 路径构建 Android release APK 时需把生成文件随副本一并补齐（历史：批次 3 靠复制 32 个生成文件解决）。

### 共享盘盘符、safe.directory 与 UNC 构建限制

- **不要硬编码盘符**：Parallels 共享盘以 UNC 路径 `\\Mac\PSSD\own\word-atlas-plus` 为准，盘符可能被重映射（历史：`Q:` → `W:`），文档与脚本应按实际挂载点定位。
- **git 安全目录**：共享盘属 UNC 路径，git 首次使用需登记两条 `safe.directory`（主仓 + 子模块各一条）：

```bash
git config --global --add safe.directory '%(prefix)///Mac/PSSD/own/word-atlas-plus'
git config --global --add safe.directory '%(prefix)///Mac/PSSD/own/word-atlas-plus/reference/word-atlas'
```

- **Flutter Gradle 不支持 UNC**：直接在共享盘上构建 Android APK 会报 `UNC path is missing hostname`。Windows 本机构建 APK 的标准流程是：把副本（**连同生成文件**）导出到本地 NTFS 路径（如 `C:\Users\lee\wa-build2`），再在该目录内执行 `melos run build:mobile`。

### 换行符与可执行位

- 根 `.gitattributes` 统一策略：文本文件按 LF 入库（`* text=auto eol=lf`），Windows 批处理文件（`*.bat` / `*.cmd`）保留 CRLF；二进制资源声明为 `binary`，不做转换。此前跨 Windows/macOS 切副本会产成整文件 CRLF↔LF 噪声 diff（如 `reading_offline_test.dart`、`gradlew.bat`），现在按此规则不再出现。
- `apps/mobile/android/gradlew` 在 Git 中必须保留可执行位（`100755`）；Windows 检出偶尔会把它重置为 `100644`，提交前用 `git update-index --chmod=+x apps/mobile/android/gradlew` 恢复，CI 的 Android job 也会显式 chmod。

### 双平台 melos / PATH

`melos.yaml` 已 PATH 化，脚本本身跨平台通用：Windows 直接用 PATH 中的 `flutter` / `dart`；macOS 需先 `export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH`（详见上文「SDK 与版本」）。切换平台时只需保证 PATH 指向 3.47.8，无需改动 `melos.yaml`。

## 代码生成命令

- 全量：`melos run generate`。
- 单包（在对应包目录下）：`dart run build_runner build`；若遇到输出冲突可加 `--delete-conflicting-outputs`。
- 需要生成的包：`core`、`network`、`storage`、`localization`、`ui_kit`、`feature_today`、`feature_atlas`、`feature_learn`、`feature_practice`、`feature_galaxy`、`feature_me`、`apps/mobile`、`apps/desktop`。
- **slang 例外**：`cd packages/localization && dart run slang`，按 `slang.yaml` 从 `lib/i18n/zh.json` / `en.json` 生成 `lib/i18n/strings.g.dart`，不走 build_runner 生成器。
- 生成物后缀：`*.freezed.dart`、`*.g.dart`、`*.retrofit.dart`（实际 Retrofit 用 `atlas_api.g.dart`）、`router.gr.dart`、`di.config.dart` / `di_standalone.config.dart`、`strings.g.dart`；已在根 `analysis_options.yaml` 中从分析范围排除。
- 生成文件是独立库（`import 'di.config.dart'`），不是 `part`；不要手工编辑。

## 生成器版本锁定

| 包 | 锁定版本 | 原因 |
| --- | --- | --- |
| `build_runner` | **2.16.1** | 2.16.2+ 要求 `analyzer >=14.3.0`，与 auto_route 生成器冲突 |
| `freezed` | **4.0.1** | 4.0.2+ 要求 `analyzer >=14.0.0` |
| `auto_route_generator` | **10.6.0** | 约束 `analyzer >=10.0.0 <14.0.0`，是整套生成器的上限 |
| `analyzer`（传递依赖） | **13.3.0** | 满足 `auto_route_generator <14` 与 `build_runner 2.16.1 >=13.3` 的交集 |
| `melos` | 8.10.1 | workspace 脚本入口 |

所有包的 `dev_dependencies` 都对 `build_runner`/`freezed` 写死版本（不是 `^`）。不要随手执行 `pub upgrade` 或放宽这些约束，否则会解析到 analyzer ≥14 而破坏 `auto_route_generator`。

代码约定：`@freezed` 类必须写成 `abstract class ... with _$X`（freezed 4）；Retrofit 的 `part` 名为 `.g.dart`，且 API 返回类型不要用 `as core` 前缀导入，否则生成代码找不到类型。

## 功能开关与可调参数（AppSettings）

字段与默认值来自 `packages/core/lib/src/domain/progress.dart` 的 `AppSettings`；设置页在 `packages/feature_me/lib/src/me_page.dart`，写入走 `meActionsProvider`。`ProgressStore.saveSettings()` 把它们存到 SharedPreferences 的 `word-atlas:settings` 键。

| 字段 | 类型 / 默认值 | 取值 | 效果与当前消费点 |
| --- | --- | --- | --- |
| `accent` | `String` / `'uk'`（`Accent.uk`） | `'uk'`、`'us'` | 口音偏好；学习页听音/拼写题自动播放时优先选该口音，缺失时回退到可用口音 |
| `autoplay` | `bool` / `true` | `true`/`false` | 听音题与拼写题进入步骤时是否自动播放发音（`learn_page` 的 `_AudioButtons.autoplayKind`） |
| `dailyNew` | `int` / `10` | 设置页滑杆 5–50 | 每日新词上限；`StudySessionService.todayPlan()` 用 `max(0, dailyNew - 今日已学)` 取新词 |
| `retention` | `double` / `0.9` | 设置页滑杆 0.7–0.98（调度器内部 clamp 0.5–0.99） | 传给 `FsrsScheduler.desiredRetention`，决定复习间隔；修改后 `MeActions` 会 invalidate `fsrsSchedulerProvider`，立即重建调度器 |
| `theme` | `String` / `'system'` | `'system'`、`'light'`、`'dark'` | 宿主 `ThemeMode`；standalone 入口的 `system` 模式跟随平台亮度 |
| `sfx` | `bool` / `true` | `true`/`false` | 音效开关；设置页 Switch 可切换（`MeActions.setSfx` → `saveSettings`）；feature_me 本身不播放音频，实际生效点在音频播放模块 |
| `spell` | `bool` / `true` | `true`/`false` | 设置页 Switch 可切换；决定学习模块是否出拼写题（core `StudySessionService.quizKind()`：稳定度较高 `s >= 4` 或低概率抽样时启用） |
| `startLevel` | `int` / `0` | CEFR 索引（对应 `AtlasInfo.cefr`） | `StudySessionService.nextNew()` 的起始难度，先按该级别取新词，不足再从 0 级补齐 |
| `onboarded` | `bool` / `false` | `true`/`false` | 新手引导完成标记；当前代码中仅持久化，未见读取点 |
| `dataset` | `String` / `'open'` | 数据集标识 | 设置项；当前代码中仅持久化，未见读取点 |
| `ambience` | `String` / `'stars'` | `off`、`stars`、`rain`、`sea`、`forest`、`fire`、`voyage`、`cafe` | 环境音场景选择；设置页选项切换后即时 `saveSettings` |
| `ambienceVolume` | `double` / `0.45` | 0–1 | 环境音音量；已有写入方法，当前代码中未见播放链路读取 |
| `splash` | `bool` / `true` | `true`/`false` | 启动闪屏开关；当前代码中仅持久化，未见读取点 |

补充：

- 设置写入统一走 `MeActions._update()`：`ProgressStore.saveSettings()` 后立即 invalidate `progressStreamProvider` / `appSettingsProvider` / `fsrsSchedulerProvider`，界面与调度即时刷新。
- `Progress.datasetId` 默认 `'word-atlas-open'`，与 `AppSettings.dataset` 不同；它参与本地进度键 `word-atlas:v2:word-atlas-open`（见 `storage/lib/src/local_progress_store.dart`）。
- 备份 JSON 形如 `{"app":"word-atlas","exportedAt":...,"progress":{...},"settings":{...}}`。导入备份会把进度与设置一并落盘并刷新 providers；「清除进度」只清 `Progress`，`AppSettings` 保留。

## FSRS 参数

来自 `packages/core/lib/src/fsrs/fsrs.dart` 的 `FsrsScheduler`（对齐 ts-fsrs FSRS-6）：

| 参数 | 值 | 说明 |
| --- | --- | --- |
| `desiredRetention` | 构造默认 `0.9`；运行时由 `fsrsSchedulerProvider` 读 `AppSettings.retention` 覆盖 | 目标记忆率 |
| `weights` | 21 个官方默认权重（见下） | 最后一个 `w20 = 0.1542` 为 decay，`DECAY = -w20` |
| `learningSteps` | `[1, 10]` 分钟 | 新词 Again/Hard 进第 1 步、Good 进第 2 步、Easy 直接毕业 |
| `relearningSteps` | `[10]` 分钟 | 复习词 Again 后进入重学 |
| 兼容常量 | `learningStepsMinutes = 1`、`relearningStepMinutes = 10` | 保留给旧 API |
| `masteredStability` | `21.0` 天 | `isMastered = st == Review && s >= 21` |
| 卡片状态 | `0=New, 1=Learning, 2=Review, 3=Relearning` | 与 ts-fsrs 一致 |
| `sMin` / `sMax` | `0.001` / `36500.0` | 稳定度上下限；间隔整数 clamp 1–36500 天 |
| `enableFuzz` / `enableShortTerm` | `true` / `true` | 多日间隔加确定性 ±5% fuzz；同日短时复习走 short-term 稳定度公式 |

```dart
[0.212, 1.2931, 2.3065, 8.2956, 6.4133, 0.8334, 3.0194, 0.001,
 1.8722, 0.1666, 0.796, 1.4835, 0.0614, 0.2629, 1.6483, 0.6014,
 1.8729, 0.5425, 0.0912, 0.0658, 0.1542]
```

评分换算（`StudySessionService.gradeFor()`）：答错 → `Again(1)`；用了提示或超时 → `Hard(2)`；拼写题快且对 → `Easy(4)`；其余 → `Good(3)`。超时阈值：拼写题慢 20s / 快 6s，其他题慢 9s / 快 2.5s。每轮只有第一次作答更新卡片，重试不重复评分。

## API 与数据源

- Base URL：`https://0xlei.tech/words/`（`@RestApi` 与 `NetworkModule` 的 `Dio` 一致；`RemoteAtlasSource.baseUrl` 为不带尾斜杠的同一地址）。连接超时 15s、接收超时 20s。
- 端点：`atlas/index.json`（紧凑索引）、`atlas/entries/{chunk}.json`（每块 100 条）、`atlas/img/{id}.webp`、`atlas/thumb/{id}.webp`、`atlas/audio/{uk|us|ex|ex2}/{id}.mp3`。
- 媒体位标记：`1` 插画 / `2` 英音 / `4` 美音 / `8` 例句朗读 / `16` 第二例句；按位标记判断 URL 是否可用，不能假设每个词都有全部媒体。
- 数据性质：**公开静态 JSON，无鉴权、无服务端写入**。索引与分块在 `RemoteAtlasSource` 进程内缓存；学习进度、设置、打字记录全部本地存储，用户通过「我的」页导出/导入 JSON 备份。
