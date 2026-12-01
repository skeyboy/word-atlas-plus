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
