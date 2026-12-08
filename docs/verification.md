# 跨包集成验证记录

## 运行方式

```bash
cd /Volumes/PSSD/own/word-atlas-plus/packages/network
export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH
dart test test/atlas_flow_test.dart
```

结果：**8/8 通过**（Dart 3.13.7 / Flutter 3.47.8）。

## 测试文件

`packages/network/test/atlas_flow_test.dart`，纯 Dart（`package:test`），不依赖 Flutter binding。

| # | 用例 | 验证内容 |
| --- | --- | --- |
| 1 | index.json 解析 | 7298 词、19 topics、chunk=100、6 个 CEFR 级别 |
| 2 | WordRef.fromList | 7298 个引用、id 唯一、字段取值合理、order 连续 |
| 3 | todayPlan | 空进度下 fresh 受 `dailyNew` 限制、due 为空、minutes ≥ 1 |
| 4 | buildSession | 新词按 5 个一组先 intro 后 quiz、quiz 乱序且 id 不重复、选择题 4 选项含答案 |
| 5 | reviewOnly | 仅生成 quiz、无 intro |
| 6 | gradeFor + fsrs.review | Again/Hard/Good/Easy 四档、s>0、due>now、st 合法、preview 与 review 一致 |
| 7 | 序列化往返 | 生产路径 `jsonEncode`→`jsonDecode`→`fromJson` 往返一致；cards / session / days / typing / bookmarks 等字段完整还原；`AppSettings` 同理 |
| 8 | entries/0.json | 首词条 `WordEntry` 解析成功，senses / ex 非空 |

## 需注意的约束与已知差距（只报告，未修改他人文件）

1. **序列化约束：持久化必须经 JSON 字符串往返，不要在内存里直接 `fromJson(toJson())`。**
   - 位置：`packages/core/lib/src/domain/progress.g.dart` 的 `_$ProgressToJson` / `_$ActiveSessionToJson`。
   - 现象：生成的 `toJson()` 输出中，嵌套字段（`cards` / `days` / `typing` / `session` / `steps`）仍是 freezed 对象而非纯 JSON Map。因此 `Progress.fromJson(progress.toJson())`（内存直接往返）会抛 `type '_CardState' is not a subtype of type 'Map<String, dynamic>'`。
   - **生产路径是正确且安全的**：`LocalProgressStore.saveProgress` / `exportBackup` / `importBackup` 一律走 `jsonEncode(progress.toJson())` → `jsonDecode` → `Progress.fromJson`。`jsonEncode` 会递归调用每个 freezed 子类的 `toJson()`，`jsonDecode` 后得到纯净 `Map<String, dynamic>`，强转成立。集成测试第 7 项已用该真实路径验证，往返一致、数据安全。
   - 结论：这不是产品 bug，无需修改生成配置。只需记住"序列化往返要经过 JSON 字符串"，各嵌套模型（`CardState`/`DayStat`/`TypingRound`/`StudyStep`）自身的 `toJson/fromJson` 均正确。

2. **星图手势已补齐（2026-12-01 批次）。** `feature_galaxy` 现已实现 GAL-02：拖拽旋转、双指/滚轮焦点缩放、两段式点击、dwell/长按选中、命中反变换与 reduce-motion 降级，逻辑层 `galaxy_gesture.dart` 有 17 条单测。原「仅 onTapUp」差距关闭。

3. **测试首次运行出现的瞬时 `SIGTERM`（exit 137）**：`dart test` 在依赖解析阶段被外部终止；重跑后正常通过，未复现，判定为环境瞬时问题。

---

## 2026-12-01 P1 批次验证（Books 朗读/Me 计划/Today 三态/Galaxy 手势/授权链）

### 1. 全仓静态分析

`flutter analyze --no-pub`（workspace 全量）→ **No issues found**。

### 2. 单元与集成测试

统一加 `DART_HOOKS_DISABLED=1`（沙盒 native asset hook 限制）。

| 包 | 用例数 | 覆盖 |
| --- | --- | --- |
| packages/core | 31 | 模型兼容 + ContentPolicy + 考试计划字段 + BooksPrefs.highlight |
| packages/network | 8 | Atlas 数据流与序列化往返 |
| packages/feature_reading | 6 | `[[id\|text]]` 解析 |
| packages/feature_today | 14 | 时段问候边界、今日一词稳定性、目标公式、周柱、会话意图一次性消费 |
| packages/feature_me | 13 | 考试计划 7 种状态、need/daily 公式、clamp 5–60、effectiveDaily 回落 |
| packages/feature_books | 2 | 句级朗读队列构建（en/zh、无音频跳过）、章末词表排序与 24 上限 |
| packages/feature_galaxy | 17 | 旋转/缩放钳制、命中反变换、拖拽误触、pinch 与点击互斥 |
| apps/mobile | 6 | DI 冒烟 2 + 路由契约 4 |
| apps/desktop | 1 | DI 冒烟 |

### 3. 阻断级发现：主 tab 深链不可达（已修复）

- **现象**：`/atlas?view=galaxy` 只匹配到 `MainShell` 根节点，子路由不命中；`/galaxy` 的 `RedirectRoute` 因此把用户送回首页，星图深链与 Today「查看已学词卡」跳转均失效。
- **根因**：`AutoRoute` 对未声明 `path` 的子路由用 `route name` 生成路径（`Atlas`/`Read`/`Practice`/`Me`，PascalCase），而深链与重定向目标写的是小写 `/atlas`。auto_route 路径匹配区分大小写。
- **修复**：两端 `apps/{mobile,desktop}/lib/src/router.dart` 的 `MainShell` children 显式声明 `path: 'atlas' | 'read' | 'practice' | 'me'`（子路径不能以 `/` 开头，写成 `/atlas` 会触发 assert）。
- **回归**：`apps/mobile/test/router_paths_test.dart` 4/4 —— `/atlas?view=galaxy` 解析到子路由且 `view=galaxy`、`/galaxy` 重定向保留 `redirectedFrom`、`/read` `/me` `/practice` 可达、`/learn` 顶层路径正常。
- **经验**：跨包手写 `PageRouteInfo` 时，`path` 必须与深链/重定向约定一致；新增 tab 时同步补路由契约测试。

### 4. 授权闸门（ContentPolicy）

- release/AOT 构建默认 `remoteCopyrightedEnabled == false`，`feature_books` 书架显示 `licenseBlocked` 空态与 `licenseNotice` 页脚，不再拉取/展示受版权保护的正文与音频。
- 调试、profile、测试构建不受限，保证内部验证；公开分发需 `--dart-define=CONTENT_LICENSE=granted` 且授权文件齐备（见 `docs/licensing/preflight-checklist.md`）。
- 注意：Web 构建没有 `dart.vm.product` 兜底，Web 预览必须由部署侧屏蔽书房数据访问。

### 5. 构建产物

| 目标 | 命令 | 结果 |
| --- | --- | --- |
| macOS（desktop，debug） | `flutter build macos --debug --no-pub` | ✓ `build/macos/Build/Products/Debug/word_atlas_desktop.app`（1m02s） |
| Android（mobile，release） | `flutter build apk --release --no-pub` | ✓ `build/app/outputs/flutter-apk/app-release.apk`（60.2MB，1m04s） |

构建日志仅有既有第三方告警（audio_session 未使用返回值、Metal 搜索路径缺失），无代码问题。

> release APK 使用的是默认 `CONTENT_LICENSE=internal`：安装到设备后书房会走授权阻断态（显示说明而非正文），这是本批次预期的合规行为；需要验证正文时用 debug/profile 构建。

---

## 2026-12-01 P2 批次验证（Books 缓存/音频会话、Me 设置与关于页、Galaxy HUD、Today 路线）

### 1. 全仓静态分析

`flutter analyze --no-pub`（workspace 全量）→ **No issues found**。

### 2. 单元与集成测试（133 条）

| 包 | 用例数 | 覆盖 |
| --- | --- | --- |
| packages/core | 31 | 模型兼容（含 P2 新字段默认值）+ ContentPolicy |
| packages/network | 8 | Atlas 数据流与序列化往返 |
| packages/storage | 10 | 章级缓存：网络成功写盘、内存/磁盘命中、断网回退、prefetch 静默、章数与字节 LRU、命中刷新、损坏 JSON 回源、clearCache |
| packages/feature_reading | 6 | `[[id\|text]]` 解析 |
| packages/feature_today | 23 | 原 14 + 路线面板 9（6 档补零、mastered 边界 st=2&s≥21、seen 统计、空 refs、分母 0） |
| packages/feature_me | 19 | 考试计划 13 + 设置格式 6（起点映射与钳制、备份文件名、30 MiB 边界、UTF-8 字节） |
| packages/feature_books | 2 | 句级朗读队列、章末词表排序与 24 上限 |
| packages/feature_galaxy | 26 | 手势 17 + HUD 9（随机选星不越界、居中 pan 反变换、缩放边界、focusScale 钳制） |
| apps/mobile | 7 | DI 冒烟 2 + 路由契约 5（新增 `/atlas?level=B1` query 断言） |
| apps/desktop | 1 | DI 冒烟（`BooksSource` 断言更新为 `CachedBooksSource`） |

统一加 `DART_HOOKS_DISABLED=1`（沙盒 native asset hook 限制）。

### 3. 本批次关键实现约束

1. **缓存分层**：内存 LRU（4 章）→ 磁盘 `<appSupport>/books-cache/<book>/ch-<n>.json`（索引 `index.json`，12 章 / 3 MiB 上限，按 `lastUsed` 淘汰）→ 网络。命中磁盘时**不发网络请求**，网络失败再兜底查盘，保证断网续读已缓存章。
2. **缓存实现 Flutter-free**：`CachedBooksSource` 不 import Flutter，目录由宿主注入（`booksCacheSupportDirectory`），因此可在 `dart test` 下用临时目录完整验证。
3. **音频会话**：`AudioSessionConfiguration.music()` 幂等配置；`interruption begin` → pause + 标记，`end` 不自动续播；`becomingNoisy` → pause；同一次中断只提示一次。iOS 增加 `UIBackgroundModes: audio`。
4. **平台差异**：阅读设置面板按平台/宽度切换底部抽屉与 420 桌面对话框；正文桌面 760 居中；输入框聚焦时不拦截空格/方向键；`didChangeMetrics` 后夹滚动偏移。
5. **主题扩展**：`AppTheme.resolve(palette, brightness)` 统一出 6 套配色（classic/aurora/starlight × 明暗），组件只用 `colorScheme` 与 `AppPalette`，不写死颜色。
6. **路线数据口径**：`mastered` 与图鉴同源（`st == stateReview && s >= masteredStability`，直接引用 core 常量），避免两处判定漂移。

### 4. 构建产物

| 目标 | 命令 | 结果 |
| --- | --- | --- |
| macOS（desktop，debug） | `flutter build macos --debug --no-pub` | ✓ `build/macos/Build/Products/Debug/word_atlas_desktop.app`（43s） |
| Android（mobile，release） | `flutter build apk --release --no-pub` | ✓ `build/app/outputs/flutter-apk/app-release.apk`（60.6MB，1m32s） |
| macOS（desktop，debug，P3 复验） | `flutter build macos --debug --no-pub` | ✓ 同一产物（44s，`pod install` 后链接通过） |
| Android（mobile，release，P3 复验） | `flutter build apk --release --no-pub` | ✓ `app-release.apk`（61.3MB，1m17s；新增 `audio_service`） |

新增插件（`share_plus`、`audio_session`、`path_provider`、`audio_service`）在两端均链接成功；`audio_service` 只在 Android/iOS 运行时启用（`defaultTargetPlatform` 判定），macOS 构建不受影响。日志仅有既有 Metal 搜索路径与 Built-in Kotlin 迁移提示，无代码问题。

### 5. P3 批次（同日，闭环遗留 + 增强）

#### 5.1 地基（lead 直接落地）

| 项 | 文件 | 说明 |
| --- | --- | --- |
| 考试计划下沉 | `packages/core/lib/src/study/exam_plan.dart` | `ExamPlan`/`ExamPlanStatus`/`computeExamPlan`/`examTargetLevel` 从 `feature_me` 迁入 core；`feature_me/src/exam_plan.dart` 保留 re-export，Me 侧无需改动 |
| 计划驱动取词 | `packages/core/lib/src/study/session.dart` | `todayPlan` 在 `planAuto` 生效时用反推额度与「起点~目标分 CEFR」范围取新词，范围内不足才回落；`effectiveDailyNew` 暴露给 UI |
| 话题路线 | 同上 | `nextNew` 先取所选话题（`routeTopic` 为 `AtlasInfo.topics` 下标）的词，取完再回落全局；非法下标按不限话题 |
| CEFR 口径 | `exam_plan.dart` 注释 + `feature_today/exam_banner_logic.dart` | 数据集 `cefr = [A1,A2,B1,B2,C1,C2]`，**idx3 = B2**；调研文档括注的 B1 有误，展示标签与 core 取词范围统一按索引 |
| Web 授权闸门 | `packages/core/lib/src/licensing.dart` | 新增 `isWebBuild`（`dart.library.js_interop` / `dart.library.html`），`remoteCopyrightedEnabled = (!isProductBuild && !isWebBuild) || granted` |

#### 5.2 各模块

| 模块 | 任务 | 交付要点 |
| --- | --- | --- |
| Books | BK-19 后台播放 | `BooksBackgroundAudio`（`audio_service`）只做控制表面：`init`（Android/iOS，失败降级 no-op）、`bind/unbind`、`publish`（mediaItem + playbackState + position）、`idle`；`ReadingEngine` 在播放前 bind、5 处状态变化 publish、dispose 清通知。通知栏/锁屏可播放、暂停、上下句、拖动进度 |
| Books | BK-20 / BK-21 | 备份测试 3 场景（书籍+drills 往返、旧备份缺字段、缺 settings）；播放器/正文/句进度语义标签，reduce-motion 下自动滚动改为 `jumpTo` |
| Atlas | AT-04 + a11y | 过滤抽纯函数（`atlas_filter.dart`）在 controller 缓存；缩略图按 tile 尺寸解码；`cacheExtent` 与 repaint 边界；视图切换保持滚动；搜索/清空/结果数语义（结果数 liveRegion） |
| Galaxy | GAL-04 | `constellation.dart`（80% 点亮、按点亮率排序）、星座面板（展开/收起、单座分享）、HUD 第 6 按钮；`constellation_poster.dart` 用 `PictureRecorder` 自绘 1080×1350；分享统一 `XFile.fromData`，移除 `dart:io`/`path_provider` |
| Today | TL-22 | 四态横幅（未设置/已过/当天/倒计时），冲刺周与落后标签、范围进度、`examAutoHint`/`examFixedHint` 分流；设置 Sheet 保存后失效设置与进度 provider |
| ui_kit / apps | 功能导览 | `TourOverlay` 六页（欢迎 + 五个 tab）、跳过/下一步/完成、Esc 跳过、Enter/→ 翻页、遮罩屏蔽底层交互与读屏；Me「再看一遍」改为 `tourReplayProvider.replay()` 即时重播 |

#### 5.3 测试矩阵（`DART_HOOKS_DISABLED=1 flutter test --no-pub`）

| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 40 | +9（会话计划 7：话题优先/话题不足回落/非法下标/planAuto 额度/范围外不取/过期回落；另含既有 31 + 注释口径） |
| packages/network | 8 | — |
| packages/storage | 13 | +3 备份（books/drills 往返、旧备份缺字段、缺 settings） |
| packages/feature_reading | 6 | — |
| packages/feature_today | 46 | +23 考试横幅（四态、冲刺/落后、进度比例、范围标签、日期格式） |
| packages/feature_me | 19 | — |
| packages/feature_books | 2 | — |
| packages/feature_galaxy | 40 | +14 星座与海报布局（80% 边界、排序、星点映射、进度环几何） |
| packages/feature_atlas | 8 | +8 过滤（组合筛选、空结果、空白裁剪、状态匹配） |
| packages/ui_kit | 5 | +5 导览页序与步骤文案 |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **195** | P2 的 133 → 195 |

> `feature_learn` 无 test 目录（该包逻辑由 core 会话测试与 today 意图测试覆盖）。

#### 5.4 本批次关键约束

1. **计划口径单一来源**：`computeExamPlan` 只在 core 实现一次，Me 页、Today 横幅、`todayPlan` 取词全部复用它，避免三处漂移。
2. **CEFR 索引即数据下标**：展示标签直接取 `AtlasInfo.cefr[index]`，不做「档次换算」；`examRangeLabel` 与 `computeExamPlan` 的 scope 同源。
3. **后台音频可降级**：`BooksBackgroundAudio.init()` 失败、平台不支持或测试环境时 `available=false`，绑定/发布/清理全部 no-op，前台朗读不受影响。
4. **分享不落盘**：星图与海报都用 `XFile.fromData` 内存字节，Web 端不再因 `dart:io` 编译失败；`share_plus` 不支持文件分享时只弹失败提示。
5. **导览首帧不闪**：宿主 `main()` 已 `await initialize()`，`TourOverlay` 在 `initState` 同步读 `onboarded`，首帧即决定是否显示；读完写回并由 `appSettingsProvider` 失效驱动重建。
6. **滚动性能**：过滤在 controller 内缓存 + `select` 拆分重建边界 + 按需解码，滚动期不再触发 O(n) 过滤或整页重建。

#### 5.5 构建与遗留

- 构建结果见 §4（本批次新增 `audio_service` 插件，需在双端确认链接）。
- 遗留：Android 前台服务常驻时长未做长时间压测；海报用系统字体（缺中文字形的宿主可能豆腐块）；`MeActions.setOnboarded` 已无调用方但保留；老用户升级首启会看到一次导览。


---

### 6. P4 批次（同日，转场 / 点亮 / 预取 / 词库）

#### 6.1 功能验收

| 工作流 | 任务 | 验收结论 |
| --- | --- | --- |
| Atlas | AT-05 词卡 morph | 网格点击取词卡 `RenderBox` 全局 rect 作 FLIP 起点，300ms 内插画放大到详情头部矩形（圆角 12→16），t=1 时 overlay 移除、面板同 URL 同尺寸图片接管，无白屏/闪烁；正文抽 `WordDetailContent` 与弹层共用；list / 星图 / `disableAnimationsOf` / 无图 四种情况回落原弹层；点击遮罩、右上按钮、系统 back 均可关闭 |
| Galaxy | GAL-05 mini 星图 | 完成页 `SessionGlowCard` 逐颗点亮今日新学词（1400ms + k×180ms），星位为确定性椭圆环 + FNV-1a 抖动；`AppSettings.starLit` 或 reduce-motion 关闭动画后一次性全亮；`sfx` 控制 `SystemSound.click`；空会话只显示「还没有新点亮的星」；「在图鉴中查看星图」经 `replacePath('/atlas?view=galaxy')` |
| Me | 点亮动画开关 | 学习区新增开关写回 `AppSettings.starLit`，即时影响完成页动画 |
| Today | TL-24 预取 | Today 数据就绪 800ms 后按 `due(≤4)+fresh(≤6)` 预热词条分块（同 chunk 只请求一次），今日页 post-frame 仅一次预热缩略图；异常全部静默，进学习页首帧即可命中词条缓存 |
| ME | 词库切换消费 | 切到 `private` 立即生效：进度键切到 `word-atlas:v2:word-atlas-private`（旧库写回、新库载入或空进度），`atlasSourceProvider` 重解析为 `LocalAtlasSource`，图鉴/Today/Me 统计随之重算；私有词库为空时拒绝切换并提示；「导入本地词库」解析校验后写入并让本地源失效；重启按 `settings.dataset` 自动回切对应进度 |

#### 6.2 测试矩阵（`DART_HOOKS_DISABLED=1 flutter test --no-pub`）

| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 49 | +9 本地词库解析（合法/缺 id/CEFR 兜底/空 words/非法 JSON/topics 索引/media 标记） |
| packages/network | 13 | +5 `LocalAtlasSource`（索引/引用/分块/空库抛错/缓存失效） |
| packages/storage | 19 | +6 词库切换（新库空进度/切回恢复/坏 JSON 回落/clear 只清当前库） |
| packages/feature_reading | 6 | — |
| packages/feature_today | 46 | — （预取逻辑在 ui_kit 覆盖） |
| packages/feature_me | 19 | — （`setDataset` 行为由 storage/network 用例兜底） |
| packages/feature_books | 2 | — |
| packages/feature_galaxy | 53 | +13 点亮逻辑（星序去重/未评分补尾/节奏/负索引/星位界内与不重合/确定性） |
| packages/feature_atlas | 18 | +10 morph 几何（端点/中点/窄宽屏目标矩形/四种回落判定） |
| packages/ui_kit | 19 | +14 预取（上限/去重/chunk 计算/暖机去重/异常静默/缩略图开关） |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **252** | P3 的 195 → 252 |

#### 6.3 本批次关键约束

1. **词库切换不允许「半生效」**：`dataset` 改变必须同时完成「设置落盘 + 进度键切换 + 数据源重建」，缺任一步会出现跨库串进度；`LocalProgressStore.switchDataset` 先写回旧键再读目标键，`clear()` 只清当前库。
2. **私有词库必须可校验**：`AtlasWordbook.tryParse` 是唯一入口，非法/空库返回 `null` 而不是抛异常；UI 据此拒绝切换，`LocalAtlasSource` 对已损坏数据才抛 `StateError` 供错误态展示。
3. **morph 只在有图网格启用**：list/星图/无插画/reduce-motion 一律回落弹层，避免「放大到空白」。
4. **点亮节奏双闸门**：`settings.starLit` 与 `MediaQuery.disableAnimationsOf` 任一关闭即一次性点亮；音效沿用 `settings.sfx`，不引入音频资源。
5. **预取不阻塞首帧**：延迟 800ms + `ref.mounted` 守卫 + 异常静默；缩略图预热由页面 State 标记只触发一次，避免 rebuild 重复下载。

#### 6.4 构建与遗留

| 目标 | 命令 | 结果 |
| --- | --- | --- |
| macOS（desktop，debug） | `flutter build macos --debug --no-pub` | ✓ `word_atlas_desktop.app` |
| Android（mobile，release） | `flutter build apk --release --no-pub` | ✓ `app-release.apk`（61.5MB，44s） |

遗留：
- 私有词库无音频；无 `img` 时插画回落公开库同 id 地址，公开库无该 id 会 404（各消费点有 errorWidget 兜底）。
- 备份仍只导出当前词库进度；导入另一词库的备份会写入其 datasetId 键，但不自动切换 `settings.dataset`。
- morph 未做 widget 级动画断言（纯几何单测）；点亮动画与 `SystemSound` 需真机确认。
- 词库选择仍仅 `kDebugMode` 可见（导入入口对调试构建开放），正式发布前需产品确认是否上线自定义词库。

---

### 7. P5 批次（同日，话题 / teaser / 开场 / 词库工具）

#### 7.1 功能验收

| 工作流 | 任务 | 验收结论 |
| --- | --- | --- |
| Today | TL-21 话题磁贴 | 逐话题统计 seen/mastered 与图鉴同口径（`isMasteredCard`）；磁贴点击 `/atlas?topic=<key>&view=grid`，Atlas `?topic=` 一次性应用且 key 必须命中 `info.topics`；顺带修复 level 深链在 provider 已缓存时不触发的回归；星图入口卡跳 `/atlas?view=galaxy` |
| Today | TL-25 缩略图 | ≤5 张今日新词 56×56 缩略图，`errorBuilder` 降级金底 + 词首字母，`loadingBuilder` 占位；空计划整块隐藏 |
| Today | TL-27 | `TodayState.recentMistakes` 删除，无死代码 |
| ui_kit | TL-26 星光开场 | 每日一次（`splashDate` 落盘 + 幂等保护）；星点确定性布局、界内、两两 ≥24；2.2s 逐颗点亮；hover 高亮、点星弹「★ n」并回调宿主；点任意处 / 跳过 / 动画结束三路关闭；reduce-motion 静止全亮但不自动关闭；`settings.splash` 关闭即不出现；Today 接入 `onStarTap` 按今日计划词序打开词卡 |
| 词库 | 模板 / 校验 | `wordbookTemplate()` 导出 3 条示例（含缺 id 演示）且自身通过校验；`validateWordbook` 根因 + 逐词问题（≤10 条，超出合并），Me 导入前先校验并展示「{n} 个词，{t} 个话题」或问题清单 |
| 备份 | 分组导出/导入 | `exportAllBackups` 导出 `kind:grouped` + 两词库 `progresses`；`importBackup` 自动识别单库/分组并逐键写回，当前词库进度随之切换显示；分组导入后 `importedDatasetCount` 供 UI 显示「已导入 n 个词库的进度」 |

#### 7.2 测试矩阵（`DART_HOOKS_DISABLED=1 flutter test --no-pub`）

| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 59 | +10 词库校验（模板自校验、根因、逐词问题、重复单词、issues 合并） |
| packages/network | 13 | — |
| packages/storage | 26 | +7 分组备份（往返、单库兼容、缺键、未知 datasetId、计数） |
| packages/feature_reading | 6 | — |
| packages/feature_today | 54 | +8 话题磁贴统计（口径/空话题/越界/顺序） |
| packages/feature_me | 19 | — |
| packages/feature_books | 2 | — |
| packages/feature_galaxy | 53 | — |
| packages/feature_atlas | 24 | +6 话题深链纯函数（key 命中/去空白/与当前相同/显示名不可作 key） |
| packages/ui_kit | 34 | +15 开场逻辑（三态/日期键/星点数量截断/界内/间距/确定性/退化画布） |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **298** | P4 的 252 → 298 |

#### 7.3 本批次关键约束

1. **每日一次的判定必须幂等**：`shouldShowSplash` 只依赖 `settings.splash` 与 `splashDate != todayKey`，关闭路径统一走「写日期 + invalidate」，连点/快速重启都不会二次弹出。
2. **深链一次性应用**：`?topic=` 与 `?level=` 同模式（post-frame + applied 标记），并修复了 provider 已缓存时 listen 不触发导致深链失效的问题。
3. **缩略图降级不破版**：失败/加载中都有兜底视觉，私有词库无图与断网表现一致。
4. **分组备份向后兼容**：旧单库格式导入行为不变；未知 datasetId 键也写回（不丢用户数据），但导出端只包含已知两词库。

#### 7.4 构建与遗留

| 目标 | 命令 | 结果 |
| --- | --- | --- |
| macOS（desktop，debug） | `flutter build macos --debug --no-pub` | ✓ `word_atlas_desktop.app` |
| Android（mobile，release） | `flutter build apk --release --no-pub` | ✓ `app-release.apk`（61.6MB，39s） |

遗留：
- 星光开场星点尚未接词库数据（hover 只显示序号，点星走今日计划词序），完整联动（hover 显示词形）列入下批。
- 分组备份文件名未与单库区分，旧版本 App 读到分组备份会失败；需在导出文件名或 UI 提示上区分。
- 开场夜空背景为固定深色（浅色主题下刻意压暗），主题化需另加调色板映射。
- 动画类功能（morph / 点亮 / 开场）均为纯逻辑单测 + 临时 widget 冒烟，需真机确认观感。

---

### 8. Android 前台服务压测方案

目标：验证书房朗读在 Android 12+（重点 14/15，targetSdk ≥ 34）下的前台服务常驻、暂停释放与任务移除清理，覆盖 `docs` 遗留的「前台服务常驻时长未压测」。

前置条件：

- 真机优先（至少一台 Android 14+），安装 release/profile 包：`flutter run --release` 或 `adb install -r build/app/outputs/flutter-apk/app-release.apk`。
- 已按 audio_service 要求声明 `WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`，以及 `foregroundServiceType="mediaPlayback"` 的 `AudioService` 与 `MediaButtonReceiver`（见 `apps/mobile/android/app/src/main/AndroidManifest.xml`）。
- 统一变量与观察命令：

```bash
PKG=com.skeyboy.wordAtlasMobile
# 前台服务状态：重点看 isForeground / foregroundServiceType / startRequested
adb shell dumpsys activity services $PKG | grep -i -A12 audioservice
# 媒体会话状态：重点看 state=PlaybackState {state=3(PLAYING)/2(PAUSED)}
adb shell dumpsys media_session | grep -i -A12 wordatlas
# 唤醒锁：确认播放时有 audio_service 的 wakelock，暂停后释放
adb shell dumpsys power | grep -i -E "wake|audio"
# 实时日志：onTaskRemoved / 服务启停 / 异常
adb logcat -c && adb logcat -s AudioService:D AudioServicePlugin:D flutter:D
```

#### 8.1 场景一：30 分钟后台连续朗读（锁屏）

1. 进入书房 → 章节 → 开始朗读，确认通知栏出现「书房朗读」且进度随句更新。
2. 按电源键锁屏，保持不插电、不操作，计时 30 分钟。
3. 每 10 分钟执行一次 `dumpsys activity services` 与 `dumpsys media_session`，并记录通知栏进度。

预期：

- 30 分钟内通知不消失、锁屏媒体卡片持续显示当前章节/句子，进度持续推进，无跳句/卡死。
- `dumpsys activity services` 中 `AudioService` 始终 `isForeground=true` 且 `foregroundServiceType=mediaPlayback`。
- `dumpsys media_session` 中状态为 `PLAYING`，position 单调递增。
- `dumpsys power` 中仅存在一条 audio_service 持有的 wakelock；30 分钟耗电无异常飙升（对照同机型纯待机基线，允许 OEM 差异）。

#### 8.2 场景二：暂停 1 小时后前台服务释放

1. 播放中通过通知栏「暂停」。
2. 锁屏静置 1 小时，期间不打开 App、不点击通知。
3. 1 小时后执行检查命令。

预期：

- `androidStopForegroundOnPause: true` 生效：通知仍可作为普通通知存在（可被划掉），但服务已退出前台。
- `dumpsys activity services` 中不再出现 `isForeground=true`（服务可能仍被进程绑定，**以是否前台为准**，不以服务条目消失为准）。
- `dumpsys power` 中 audio_service 的 wakelock 已释放；`dumpsys media_session` 状态为 `PAUSED`。
- 恢复播放可正常重新进入前台，不抛 `ForegroundServiceStartNotAllowedException`。

判定：若 1 小时后仍是 `isForeground=true`，说明暂停未释放前台，需回查 `androidStopForegroundOnPause` 与 playbackState 是否真的变为暂停态。

#### 8.3 场景三：划掉最近任务

1. 播放中按 Home 回到桌面，打开最近任务列表。
2. 将 App 卡片向上划掉。
3. 2 秒内观察通知栏与声音，执行 `dumpsys activity services`。

预期：

- 朗读立即停止，媒体通知消失；重新打开 App 不会自动续播。
- `logcat` 可见 `onTaskRemoved` 相关调用；`dumpsys activity services` 中服务不再处于前台，随后被系统回收。
- 若系统直接杀进程，音频与通知同样消失，视为通过。

说明：audio_service 0.18.19 的 `AudioService.onTaskRemoved` 只回调 Dart 层；本仓库已在 `BooksAudioHandler.onTaskRemoved` 中暂停朗读并 `idle` 清理，不依赖系统 `stopWithTask` 属性。

#### 8.4 场景四：耳机拔出（becoming noisy）

1. 插入有线耳机或连接蓝牙耳机，开始朗读。
2. 播放中拔出耳机 / 断开蓝牙。

预期：

- 1 秒内自动暂停（`AudioSessionCoordinator` 监听 `becomingNoisyEventStream`），通知切换为「播放」按钮。
- 声音不会外放；`dumpsys media_session` 状态变为 `PAUSED`，前台服务按 8.2 的规则释放。

#### 8.5 场景五：低电量模式 / 省电模式

1. 打开系统「省电模式」（或 `adb shell settings put global low_power 1`）。
2. 锁屏播放 10 分钟，期间每 3 分钟检查通知与进度。
3. 结束后恢复：`adb shell settings put global low_power 0`。

预期：

- 播放不中断、通知不消失、进度正常推进；`dumpsys activity services` 仍为 `isForeground=true`。
- 部分 OEM 可能限制后台网络导致缓冲变慢，允许短暂 `BUFFERING`，但不得出现服务被回收或通知被移除。

#### 8.6 判定汇总

| 场景 | 通过标准 | 关键命令 |
| --- | --- | --- |
| 30 分钟锁屏播放 | 通知/进度存续，服务持续前台，wakelock 单条 | `dumpsys activity services`、`dumpsys media_session`、`dumpsys power` |
| 暂停 1 小时 | 退出前台、wakelock 释放、通知可划掉 | `dumpsys activity services`、`dumpsys power` |
| 划掉最近任务 | 声音停、通知消失、无自动续播 | `logcat`、`dumpsys activity services` |
| 拔耳机 | 1 秒内暂停且不外放 | `dumpsys media_session` |
| 省电模式 | 10 分钟播放不中断、服务不回收 | `dumpsys activity services` |

记录要求：每个场景记录机型、Android 版本、构建类型、开始/结束时间、`dumpsys` 关键片段与耗电百分比，附在测试报告中。

---

### 9. P6 批次（同日，hover 词形 / 偏好弹层 / 海报字体 / 前台服务）

#### 9.1 功能验收

| 工作流 | 任务 | 验收结论 |
| --- | --- | --- |
| Today | TL-26 星点接词形 | `starLabel` 词形优先 / `★ n` 回落；hover 深色胶囊 + 点击主题气泡同位不跳动，TextPainter 实测宽度（64–200、画布内 clamp、单行省略）；Semantics 读词形；Today `starLabels` 按 plan 序循环补齐到星点数上限，hover 所见即点击所开 |
| Today | TL-23 学习偏好弹层 | 起点 0–5 六档（planAuto 时低档禁用并提示）、路线 sequential/topic、话题列表（首项「不限」）+ `applyLearningPrefs`（sequential 强制清 routeTopic、clamp 越界）；保存走 `persistExamSettings` 立即重算今日计划；入口为路线卡右上 tune 按钮 |
| Galaxy | 海报词字体 | `posterWordStyle` 委托 `AppFonts.wordStyle`，主词/副词/品牌词按 `settings.wordFont` 渲染；`wordFont=null` 与旧行为一致；classic letterSpacing 0.6 其余 -0.2 由 AppFonts 决定 |
| Me | 分组备份提示 | 「导出全部词库」副文案说明分组格式与旧版本不兼容；单库/分组两个入口用途可区分 |
| Books | Android 前台服务 | 发现并修复历史缺陷：audio_service 0.18.19 插件 manifest 为空，宿主缺服务/权限声明导致 Android 媒体会话始终静默降级；补三项权限 + AudioService(`foregroundServiceType="mediaPlayback"`)/MediaButtonReceiver，`MainActivity` 继承 `AudioServiceActivity`；`idle()` 经 `shouldReleaseForeground` 置 idle 退出前台，`onTaskRemoved` 暂停+清通知+迟到 publish 抑制；人工压测方案见 §8 |

#### 9.2 测试矩阵（`DART_HOOKS_DISABLED=1 flutter test --no-pub`）

| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 59 | — |
| packages/network | 13 | — |
| packages/storage | 26 | — |
| packages/feature_reading | 6 | — |
| packages/feature_today | 70 | +16 学习偏好（起点档位/planAuto 锁定/路线/话题列表/归一化 clamp 与清 routeTopic） |
| packages/feature_me | 19 | — |
| packages/feature_books | 8 | +6 前台释放判定（播放中不释放 / idle 释放 / 不可用 / 保守未知态 / ready 等 / playing 优先） |
| packages/feature_galaxy | 60 | +7 海报字体（字体族映射 / fontSize 保留 / color / letterSpacing / merge 链） |
| packages/feature_atlas | 24 | — |
| packages/ui_kit | 40 | +6 starLabel（null / 越界 / 命中 / 空串 / 空白 / 序号） |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **333** | P5 的 298 → 333 |

#### 9.3 本批次关键约束

1. **hover 所见即所得**：星点标签与 `onStarTap` 用同一 plan 序（循环补齐规则一致），不允许「显示 A 打开 B」。
2. **偏好归一化只在一处**：`applyLearningPrefs` 是唯一写回点，sequential 清 routeTopic、clamp 起点越界，保证 session 取词口径不漂移。
3. **纯逻辑层不 import slang**：`starLabel`/偏好选项的文案由调用方传入或回落 `★ n`，保证纯 Dart 可测。
4. **前台服务声明必须宿主自备**：audio_service 0.18.19 不合并任何 manifest 内容，宿主缺声明 = 媒体会话静默降级（本次修复的历史缺陷）。
5. **释放判定保守**：`shouldReleaseForeground` 只在显式 idle 释放，未知/中间态一律不释放；暂停态交给 `androidStopForegroundOnPause`。

#### 9.4 构建与遗留

| 目标 | 命令 | 结果 |
| --- | --- | --- |
| macOS（desktop，debug） | `flutter build macos --debug --no-pub` | ✓ `word_atlas_desktop.app` |
| Android（mobile，release） | `flutter build apk --release --no-pub` | ✓ `app-release.apk`（61.8MB，49s） |

遗留：
- §8 五个压测场景需真机执行并记录（方案已就绪，未实机跑）。
- planAuto 与手动起点：目前允许上调（低档锁定）；若产品要完全锁定需调整 `startLevelOptions` enabled 规则。
- classic 海报字体在缺字形 Android 设备回落系统衬线，观感差异可接受。
- 超长词形气泡单行省略（200 逻辑像素封顶），如需完整显示可改两行。

---

## 10. 2026-12-01 Windows 批次验证（W0–W3：平台首次落地 / TL-30 / 书架离线包）

#### 10.1 Windows 平台首次基线（W0，lead）

| 项 | 结果 |
| --- | --- |
| 环境 | Windows 11 26H2（Parallels 共享盘 `Q:\own\word-atlas-plus`）+ Flutter 3.47.8 stable + VS Build Tools 2022 + Android SDK 36 |
| `flutter pub get`（workspace 根） | ✓ |
| `flutter analyze --no-pub`（全仓） | ✓ No issues |
| 12 包/宿主测试 | ✓ 全绿（此前从未在 Windows 验证过） |
| Windows 特有修复 | `storage/test/books_cache_test.dart` tearDown 在 Windows 删除临时目录报 errno 32（杀软短暂锁定刚读写文件），改为 5×50ms 重试删除后放弃不失败 |

#### 10.2 Windows 桌面构建与适配（W1）

| 项 | 结果 |
| --- | --- |
| `flutter build windows --debug --no-pub` | ✓（首次 224s，增量 43–64s） |
| 产物 | `apps/desktop/build/windows/arm64/runner/Debug/word_atlas_desktop.exe`（含 flutter_windows.dll / data / 插件 DLL） |
| 适配 | 窗口标题与 exe 版本资源 ProductName → `Word Atlas`；`WM_GETMINMAXINFO` 按 DPI 设最小窗口 900×600；侧栏提示 `Ctrl/⌘+1–5 · Ctrl+B 折叠`；快捷键核查（Ctrl+1–5 / Ctrl+B / Alt+S 均生效，无焦点抢占） |
| 遗留 | Meta+1–5/Meta+B 被系统快捷键拦截（平台限制）；窗口标题未随 locale 切换；macOS Runner target 仍为默认 `Runner` |

#### 10.3 测试矩阵（Windows `flutter test --no-pub`）

| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 59 | — |
| packages/network | 26 | +13 BooksAssetCache（路径校验/并发去重/磁盘命中/损坏 JSON）+ BookOfflineManager（预生成/中断/标记/断网磁盘副本） |
| packages/storage | 26 | —（Windows 清理竞态修复，不改断言） |
| packages/feature_reading | 6 | — |
| packages/feature_today | 79 | +9 TL-30（accuracyPercent / mistakeRetryIds 去重过滤上限 / mistakeRetrySession reviewOnly） |
| packages/feature_me | 19 | — |
| packages/feature_books | 13 | +5 offline_controller（入口可见性 / 进度 / 状态徽标） |
| packages/feature_galaxy | 60 | — |
| packages/feature_atlas | 24 | — |
| packages/ui_kit | 40 | — |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **360** | P6 的 333 → 360 |

#### 10.4 TL-30 学习统计页深化（W2）

- `MistakePanel`（StreakPanel 后）：今日/累计错词数与正确率（`DayStat.r - c` / `c / r` 口径与 Me 一致）+ 错词本去重词数 + 「重练 N 个错词」按钮。
- 重练链路：`SessionIntent(reviewOnly: true)` + 错词 ids（最近答错优先、去重、过滤陈旧 id、上限 120）→ 既有 `pushPath('/learn')` 深链，不新增跨包路由。
- i18n：`today.mistake*` 6 组中英文案已入 localization 包（`dart run slang` 重生成），面板消费 `t.today.mistake*`。
- 已知语义缺口：`SessionIntent` 无 `practice` 标志，重练仍按 FSRS 回写进度；若需对齐 Web「不改进度」语义，需扩展 core `StudySessionService` 与 feature_learn（后续任务）。

#### 10.5 书架封面缓存与离线包（W3）

- network 新增 `BooksAssetCache`（封面/插画二进制磁盘缓存，`books-cache/assets/`）与 `BookOfflineManager`（整书章节预热 + 封面/插画下载 + `books-cache/offline/<bookId>.json` 标记，任一失败中断）。
- feature_books：书卡封面三级降级（磁盘 → 网络 → 金色占位）、离线角标、详情页「下载离线包」（进度 n/章 + 结果反馈）、设置缓存面板覆盖状态行；`ContentPolicy` 闸门关闭或管理器未注册时入口隐藏。
- DI：两宿主 `lib/src/di.dart` 显式注册 `BooksAssetCache` + `BookOfflineManager`（isRegistered 守卫，共享单例）。
- 遗留：章节磁盘 LRU（12 章/3MiB）可能淘汰整书离线包章节且标记不自动失效（建议 storage 增加 `cachedChapterKeysFor(bookId)`）；插画落盘后阅读器暂未渲染 plate。

#### 10.6 构建与遗留汇总

| 目标 | 结果 |
| --- | --- |
| Windows desktop（debug） | ✓ `word_atlas_desktop.exe`（本批次首次在 Windows 真实构建） |
| macOS / Android | 本批次未重跑（P6 基线仍有效；文档改动与 Dart 层代码不影响已验证的原生构建产物） |

遗留（下一批候选）：
- Android §8 五场景真机压测、iOS 后台音频实测（需对应平台环境）。
- 错词重练的 `practice` 语义（不计入 FSRS 进度）扩展。
- storage 按书查询缓存键 + 整书离线标记失效联动；阅读器 plate 渲染接入本地插画。
- melos.yaml 双平台兼容（当前脚本硬编码 macOS 绝对路径，Windows 需直接 flutter 命令）。

---

## 11. 2026-12-01 批次 2 验证（W4–W7：practice 语义 / 离线完整性 / melos / 构建）

#### 11.1 W4 错词重练 practice 语义

- `ActiveSession.progressExempt`（`@Default(false)`）落盘兼容旧备份；feature_learn `SessionIntent` 透传，恢复会话保持 exempt。
- exempt 记账链路：跳过 `fsrs.review`（cards 不写）、`DayStat.r/c/n` 不记账，`DayStat.t` 照常累计（真实学习时长有效）；错词本 mistakes 保留（练习反馈非进度）。
- UI：专家模式 preview 显示「不计入进度」、完成页追加语义说明；i18n `practice.noProgress` / `practice.exemptNote` 已落地（zh/en）。
- 测试：core 62（+3）、feature_today 80（+1）；feature_learn 无测试基建（dev_deps 缺 flutter_test，本批次禁止 pub get，未补）。

#### 11.2 W5 离线包完整性链

- storage `cachedChapterKeysFor(bookId)`：按 `_disk` 索引返回真实在盘章节号（升序），缺失文件即时剔除刷盘；`loadChapter` 内存命中但磁盘副本缺失时补写。
- network `BookOfflineCoverage(marked, cachedChapters, totalChapters, complete, partial)` + `offlineCoverage()`；`refreshOfflinePack()` 只补缺失章节/资产，断网返回 failure 不抛异常；标记新增可选 `assetPaths`（旧格式只读兼容）。network 不依赖 storage（鸭子类型）。
- feature_books 三态：`OfflinePackPhase.notDownloaded/partial/ready` + `label` + `i18nLabel`；书卡角标、详情页「修复/续传」入口、缓存面板三态同步；`status()` 二值语义保留兼容。
- i18n：`books.offlinePartial/offlineNotDownloaded/offlineRepair/offlineDownload/offlineDone/offlineDownloading/offlinePackSummary` 已落地（zh/en）。
- 测试：storage 28（+2）、network 32（+6）、feature_books 17（+4）。
- 限制：磁盘 LRU 12 章/3MiB 小于书籍章节数时整书覆盖物理上不可达，refresh 明确失败；后续需离线专用容量策略。

#### 11.3 W6 melos 双平台兼容

- `melos.yaml` 脚本去 macOS 绝对路径改 PATH 命令；新增 `build:windows`（desktop debug）与 `build:web`（mobile）。保留 build:macos 标注仅 macOS。
- `dart run melos list`（15 包解析）与 `dart run melos exec --scope=word_atlas_core -- dart --version` 均 exit 0；`melos exec ... flutter test` 因 Flutter 工具全局锁冲突挂起（非配置问题）。
- docs/configuration.md 新增「Windows 平台」小节；docs/README.md 快速上手去绝对路径并补新脚本。

#### 11.4 W7 构建验证（Windows）

| 目标 | 结果 |
| --- | --- |
| Web（apps/mobile，`flutter build web --release --no-pub`） | ✗ 项目未配置 web 平台（`flutter create . --platforms web` 方可启用）——双宿主产品决策，非缺陷；不纳入本批交付 |
| Android release APK | ✗ 首次 455s 失败（Windows ARM64 + Gradle 环境）；复跑因工具全局锁悬挂已中止；日志重捕获进行中，结论待补 |

#### 11.5 测试矩阵（Windows，批次 2 终验）

| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 62 | +3 practice exempt（旧 JSON 兼容 / 会话落盘 / 不记账） |
| packages/network | 32 | +6 覆盖度 / 续传 / 断网 |
| packages/storage | 28 | +2 按书查询 / 淘汰剔除 |
| packages/feature_reading | 6 | — |
| packages/feature_today | 80 | +1 exempt 透传 |
| packages/feature_me | 19 | — |
| packages/feature_books | 17 | +4 三态 / 修复入口 |
| packages/feature_galaxy | 60 | — |
| packages/feature_atlas | 24 | — |
| packages/ui_kit | 40 | — |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **376** | 批次 1 的 360 → 376 |

> 终验：全仓 `flutter analyze --no-pub` No issues；12 包/宿主 376 条测试全绿；i18n 回填后 feature_books/learn/today analyze 复验通过。

---

## 12. 2026-12-01 批次 3 验证（X1–X4：learn 测试 / Practice 对齐 / 离线容量 / APK 诊断）

#### 12.1 X1 feature_learn 测试基建

- `pubspec.yaml` dev_dependencies 新增 `flutter_test` + `test`；新增 `test/learn_controller_exempt_test.dart` 4 条：
  exempt=true 评分不写 cards / r-c-n=0 而 t=5 / mistakes 保留 / 完成分支不回写；exempt=false 对照组 FSRS 正常推进；答错两组都保留错词本但仅普通会话写 cards；SessionIntent.progressExempt 透传落盘 + JSON 往返 + 意图一次性消费 + 冷启动恢复保持 exempt。
- 零可测性重构：controller 依赖全部可 override（ProviderContainer + FakeProgressStore/FakeAtlasSource）。
- 结果：feature_learn analyze No issues、test 4/4（原 0）。

#### 12.2 X2 Practice 模块线上对齐

- P3b：`kTypingHistoryLimit=500` + 纯函数 `appendTypingRound`（新成绩插最前、裁到最近 500），`Progress.typing` 为列表无需 schema 迁移；页面副标题明示「练习成绩单独记录，不计入单词复习进度」。
- P1：`PracticeScope`（recent/mistakes/saved/path）+ `practicePoolIds`/`pickPracticeIds`（recent 按 CardState.last 降序、mistakes 取 progress.mistakes、saved 取 bookmarks、path 取 CEFR ≥ startLevel 前 400；过滤词库外 id）；默认有学习记录→recent，否则→path；provider 参数改 `practiceKey(mode,scope)` 编码串避免 family 签名变更。
- P2：`practice_judge.dart` 归一（中文标点/弯引号/全角/空白/小写）+ 编辑距离 DP 对齐（ok/wrong/extra/missed + variant/near/merged）+ score/bestRun + 六档反馈。**纯函数已交付并单测，未接 UI**。
- i18n：`practice.scope*`、`practice.notCounted`、`practice.empty`、`practice.judge.*` 已落地（zh/en），practice_page UI 全量消费 t。
- 结果：feature_practice analyze No issues、test 24/24（原 0）。
- 未做（明确）：每轮 10 题、完整英美变体表、P3 句集/模式/逐词着色、P4 雅思专项、P2 judge 接线。

#### 12.3 X3 离线包专用容量策略

- storage `CachedBooksSource.ensureOfflinePackCapacity({chapters})`：只增不减、幂等，至少 64 章/24MiB（384 KiB/章），章节数 >64 同比放大；默认 12 章/3MiB 不变。
- network `BookOfflineManager` 新增 `configureCapacity` 回调（宿主把 storage 扩容能力注入，network 仍不依赖 storage）；未注入保持旧行为。新增 `BooksOfflineCapacityException` + hint：容量不足快速失败零下载；注入回调时 prepare 追加落盘章节二次校验。
- feature_books：容量说明常驻缓存面板、容量不足专项 SnackBar；i18n `books.offlineCapacityCaption/offlineDownloadFailed` 等已落地（UI 层消费 t，纯逻辑保留中文基线）。
- 两宿主 di.dart 已接线 `configureCapacity`（`appLocator<BooksSource>() is CachedBooksSource` → `ensureOfflinePackCapacity`）。
- 结果：storage 31（+3）、network 36（+4）、feature_books 19（+2）。
- 取舍：扩容只增不减，下载过整书离线包后实例 LRU 长期保持 64 章/24MiB。

#### 12.4 X4 Android APK 构建诊断（结论）

- 根目录直调 `flutter build apk` 报 `Target file "lib/main.dart" not found`——需在 apps/mobile 子目录执行。
- apps/mobile 在 Parallels 共享盘（UNC `\Mac\PSSD\...`）构建报 `Execution failed for task ':app:compileFlutterBuildRelease' > UNC path is missing hostname: \`：**Flutter Gradle 不支持 UNC 路径**，属环境限制非代码缺陷。
- 复制到本地 NTFS（`C:\Users\lee\wa-build-test`）后构建首次遇 X2 中间态 `PracticeScope` 编译失败；robocopy 增量同步在 Parallels 共享盘上不可靠（时间戳/缓存导致旧文件残留）。
- **最终验证成功**：`git archive HEAD` 导出干净快照 + 从原仓库复制 32 个 gitignored 生成文件（`*.g.dart`/`*.freezed.dart`/`di.config.dart`）到本地 NTFS `C:\Users\lee\wa-build2`，`flutter build apk --release --no-pub` **成功**（59.0MB，470.8s）。
- 结论：代码本身可编译；UNC 路径限制仅影响直接在共享盘构建。Windows 本机构建 APK 的标准流程：本地 NTFS 导出 + 生成文件随副本携带。

#### 12.5 测试矩阵（批次 3 终验）

| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 62 | — |
| packages/network | 36 | +4 容量配置 / 快速失败 / 二次校验 |
| packages/storage | 31 | +3 扩容幂等 / 只增不减 / 超限放大 |
| packages/feature_reading | 6 | — |
| packages/feature_today | 80 | — |
| packages/feature_learn | 4 | +4 新测试基建 |
| packages/feature_me | 19 | — |
| packages/feature_books | 19 | +2 容量说明 / 失败提示 |
| packages/feature_galaxy | 60 | — |
| packages/feature_atlas | 24 | — |
| packages/feature_practice | 24 | +24 新测试基建（500 条 / 选词 / judge） |
| packages/ui_kit | 40 | — |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **413** | 批次 2 的 376 → 413 |

> 终验：全仓 `flutter analyze --no-pub` No issues；14 包/宿主 413 条测试全绿。

---

### 13. iOS 后台音频压测方案（待真机执行）

**需 macOS + iOS 真机，本批次未执行。** 本批次只做了静态核验与配置检查；以下场景须在装 iOS 17+ 的真机上以 Release/Profile 构建逐项复核。

目标：验证书房朗读在 iOS 后台音频模式下锁屏长时朗读、锁屏/控制中心控制、前后台切换、系统中断恢复与系统开关下的行为，覆盖 roadmap §11 候选「iOS 后台音频核验」。

静态基线（已完成，无需真机）：

- `apps/mobile/ios/Runner/Info.plist:52-55` 已声明 `UIBackgroundModes: audio`；pbxproj 的 Debug/Release/Profile 三套配置 `INFOPLIST_FILE` 均指向该文件；`plutil -lint` 通过。
- audio_service 0.18.19 的 `AudioServiceConfig` **没有** iOS category 配置项（`audio_service.dart:3415-3527` 全量字段已核），Dart 侧 `_config` 无需补项。
- AVAudioSession 由 `AudioSessionConfiguration.music()` 配置成 `.playback` + `.default`（`audio_session-0.2.4/lib/src/core.dart:548-557`），播放时由 just_audio 调 `setActive(true)`（`just_audio-0.10.6/lib/just_audio.dart:1097-1098`）；audio_service iOS 插件只实例化 `AVAudioSession`（`AudioServicePlugin.m:181`）不配置会话，故 AppDelegate 未额外设置，避免与 audio_session 冲突。
- 锁屏元数据与控制中心控件由 audio_service iOS 插件的 `MPRemoteCommandCenter` / `MPNowPlayingInfoCenter` 提供（`AudioServicePlugin.m:87-99, 271-296`）；状态转 idle 时 `AudioService._stop()` 会清空锁屏卡片（`audio_service.dart:1126-1135`）。

前置条件与观察手段：

- 真机安装 release/profile 包（`flutter run --release` 或 Xcode Archive → TestFlight/Ad Hoc）；设备不要开启「低电量模式」进入 13.1–13.4 场景。
- 配置核验命令：

```bash
plutil -lint apps/mobile/ios/Runner/Info.plist
grep -n -A3 UIBackgroundModes apps/mobile/ios/Runner/Info.plist
grep -n INFOPLIST_FILE apps/mobile/ios/Runner.xcodeproj/project.pbxproj
```

- Xcode Target → Signing & Capabilities → Background Modes 中 `Audio, AirPlay, and Picture in Picture` 应为勾选，且与 Info.plist 一致；不要在两个地方重复增删。
- 日志：Xcode Organizer → Crashes / Energy / Diagnostics 查崩溃与能耗异常；Devices and Simulators → View Device Logs 抓实时日志，关注 `AVFoundation`、`AudioService`、`word_atlas` 关键字。
- 真机观察点：锁屏媒体卡片标题/副标题/进度、Control Center 控件、是否外放、前后台切换后 UI 与播放状态是否一致。

#### 13.1 场景一：锁屏连续朗读 30 分钟

1. 进入书房 → 章节 → 开始朗读，确认锁屏媒体卡片出现章节标题与当前句子。
2. 按电源键锁屏，保持不插电、不操作，计时 30 分钟。
3. 每 10 分钟点亮锁屏观察一次进度，结束后导出 Organizer 的 Energy 数据。

预期：

- 30 分钟内声音持续、锁屏卡片不消失，标题/进度随句推进，无跳句、卡在单句或无声。
- Organizer 无崩溃；Energy 中后台音频耗电与同机型同级音频 App 相当，无异常唤醒。
- 30 分钟到点后 App 仍可取回前台，`ReadingEngine.status` 保持 `playing`（UI 显示暂停按钮）。

#### 13.2 场景二：Control Center / 锁屏播放控制

1. 播放中锁屏，在锁屏媒体卡片按「暂停」；再按「播放」。
2. 上滑打开 Control Center，分别按播放/暂停、上一句/下一句，并拖动进度条。
3. 每次操作后点亮屏幕查看 App 内 UI 与当前高亮句。

预期：

- 暂停/播放立即生效，锁屏卡片按钮随之切换；App 内状态同步为 `paused`/`playing`，无「声音停了但显示播放中」或反向悬挂。
- 上一句/下一句切换章节内句子；拖动进度落到目标时间所在句并从该句续播（`_seekToPosition`）。
- 控件来源为 audio_service 的 `MPRemoteCommandCenter`，无需宿主另行注册。

#### 13.3 场景三：后台切 App 再返回

1. 播放中按 Home 切到别的 App，等待 2 分钟后再切回。
2. 切回后观察 UI、进度、锁屏卡片，再锁屏 2 分钟重复一次。

预期：

- 后台期间声音不中断，锁屏卡片持续存在；返回前台后 UI 与实际播放状态一致，逐词高亮继续推进。
- 无重复播放、无「返回后被系统静默暂停但 UI 仍显示播放」。
- 若系统因内存回收进程，声音与锁屏卡片应同时消失，重新进入 App 不自动续播。

#### 13.4 场景四：来电 / Siri 打断后恢复

1. 播放中让另一台设备拨入来电，接听或拒接后等待 10 秒。
2. 另测：播放中长按 Home / 呼叫 Siri 打断；拔掉正在使用的蓝牙耳机。
3. 观察打断期间与结束后是否自动恢复、锁屏卡片状态、App 内提示。

预期：

- 打断开始 1 秒内暂停且不外放；结束**不自动续播（设计行为）**，App 显示一次性「已中断，点按继续」提示，用户点按后从原句原位置续播。
- 锁屏卡片在暂停期间显示播放按钮，用户手动播放后恢复推进；无「底层在播但卡片显示暂停」、无「句子卡住不推进」。

设计说明：中断统一由 `AudioSessionCoordinator` 处理——开始时暂停并标记 `interrupted`，由 UI 提示一次、用户手动恢复，`play()` 会复位该标记。因此 `reader_audio.dart` 的 `_player` 显式传入 `handleInterruptions: false`，关闭 just_audio 内建的 begin 暂停 / end 自动 `play()`（`just_audio-0.10.6/lib/just_audio.dart:377-408`），避免底层自动恢复与句级队列状态（`_status` / `_word` / 通知 playing=false）失配。本场景需在真机确认单一中断源行为。

#### 13.5 场景五：静音开关（静音键）

1. 开始朗读后拨动侧边静音开关到静音，再拨回。
2. 锁屏与前台各测一次。

预期：

- 因 session category 为 `.playback`，**静音开关开启时朗读仍可听见**（媒体类音频不受静音键影响）；关闭静音后无音量突变。
- 锁屏卡片状态与 App 内状态保持一致，不因静音切换产生暂停/恢复抖动。

#### 13.6 场景六：低电量模式

1. 设置 → 电池 → 开启低电量模式；锁屏播放 10 分钟，每 3 分钟观察一次进度。
2. 结束后关闭低电量模式，再播放 3 分钟确认无残留影响。

预期：

- 10 分钟内播放不中断、锁屏卡片不消失、进度正常推进；允许因系统省电导致的短暂缓冲，但不得卡死或自行停止。
- Organizer 中无因后台音频触发的异常终止；关闭低电量模式后恢复正常速率与逐词高亮。

#### 13.7 判定汇总

| 场景 | 通过标准 | 检查方式 |
| --- | --- | --- |
| 30 分钟锁屏播放 | 卡片/进度存续，无卡句，无崩溃 | 真机观察 + Organizer Energy/Crashes |
| 锁屏/控制中心控制 | 播放/暂停/切句/拖动均同步 | 真机观察卡片与 App 内状态 |
| 切 App 再返回 | 后台不断音，前后台状态一致 | 真机观察 + Device Logs |
| 来电/Siri/耳机打断 | 1 秒内暂停，不自动续播（设计行为），手动恢复正确 | 真机观察 |
| 静音开关 | 静音下仍可听，状态不抖动 | 真机观察 |
| 低电量模式 | 10 分钟不中断，无异常终止 | 真机观察 + Organizer |

记录要求：每个场景记录机型、iOS 版本、构建类型、开始/结束时间、锁屏卡片截图、Organizer 日志片段与耗电百分比，附在测试报告中。**本批次未执行，全部待真机验证。**

---

## 14. 2026-12-02 批次 4 验证（Practice P2/P3 / 离线退出 / iOS 音频）

#### 14.1 环境恢复
- 跨 Windows/macOS 工作副本时 `.dart_tool/package_config.json` 过期导致 `flutter analyze --no-pub` 报 8488 个 URI 解析错误；`flutter pub get --offline` 后恢复 No issues。**切换平台后先 pub get，再做整合验收**。
- 本批全程 `export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH`，带 `--no-pub` 与 `DART_HOOKS_DISABLED=1`。

#### 14.2 功能验收
| 工作流 | 验收结论 |
| --- | --- |
| Practice P2 | `practice_judge` 的 ok/wrong/extra/missed/variant/near 接入页面逐词着色与明细行；六档反馈由 `practiceFeedback` 纯函数口径映射到 `t.practice.judge.*`，中英同口径；`typing` 保留 500 条且明确不计入 FSRS |
| Practice P3 | daily/ielts/mix 三组句集（每组 10 题，mix 奇偶交替）、blind/slow 偏好键 `word-atlas.dictation.v1` 持久化、音频缺失三档提示、0.75× 慢速、WPM<1s 归零与打字 260ms 跳题；P4 雅思专项仅入口占位 |
| 离线包退出 | 面板显示已打包 ID 与「清理离线包 / 收缩缓存」；storage `restoreDefaultCapacity(deleteOverflow: true)` 在两宿主 DI 中由 `releaseOfflineCapacity` 回调触发；network `deleteOfflinePack` 删标记 + 封面/插画资产，失败有中文原因与 SnackBar |
| Books 中断 | `AudioPlayer(handleInterruptions: false)` 后 just_audio 不再自动恢复；`AudioSessionCoordinator` 单一接管 begin/end 与 becomingNoisy，reader 暂停 + UI 提示，用户 `play()` 复位 `_interrupted`；修复「底层在播、引擎停在 paused、通知显示暂停」的卡句 |
| i18n | practice 页面 89 处 `t.practice.*`、books 页面 13 处 `t.books.*`，新增 84 个 key（books 17 + practice 67）；保留 `replaceAll('{x}')` 的仓库既有占位符约定；`offlineCapacityCaptionI18n` 的 `{mb}/{mib}` 不匹配已修复 |

#### 14.3 测试矩阵
| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 62 | — |
| packages/network | 42 | +6 离线包按书删除 / 标记 / 资产清理 |
| packages/storage | 35 | +4 默认容量回落 / deleteOverflow |
| packages/feature_reading | 6 | — |
| packages/feature_today | 80 | — |
| packages/feature_learn | 4 | — |
| packages/feature_me | 19 | — |
| packages/feature_books | 22 | +3 离线清理 UI 逻辑 |
| packages/feature_galaxy | 60 | — |
| packages/feature_atlas | 24 | — |
| packages/feature_practice | 44 | +20 句集 / 偏好 / judge / 指标 / 状态集成 |
| packages/ui_kit | 40 | — |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **446** | 批次 3 的 413 → 446 |

> 终验：全仓 `flutter analyze --no-pub` No issues；14 包/宿主 446 条测试全绿。

#### 14.4 构建与遗留
| 目标 | 命令 | 结果 |
| --- | --- | --- |
| macOS（desktop，debug） | `flutter build macos --debug --no-pub` | ✓ `word_atlas_desktop.app` |
| Android（mobile，release） | `flutter build apk --release --no-pub` | ✓ `app-release.apk`（62.3MB，114s） |

遗留：
- iOS 后台音频六场景（§13）与 Android 前台服务五场景（§8）均需真机执行，本批次只完成静态核验与清单。
- 英美变体表当前 197 条（枚举于 `practice_judge.dart`），完整业务数据仍需产品/线上表注入。
- 雅思专项入口仅占位 `Coming soon`；Web 平台仍未配置（产品决策）。
- `.replaceAll` 占位符方案与 slang 参数形式不同；仓库已统一采用前者，勿混用。

---

## 15. 2026-12-02 批次 5 验证（Reading R4–R9 短文模块）

生成物约定：`*.g.dart` / `*.freezed.dart` 不入 Git；切换工作副本后按序执行 `flutter pub get --offline`、`dart run slang`（localization）、`dart run build_runner build --delete-conflicting-outputs`（core/feature_reading）再 analyze。

#### 15.1 功能验收
| 工作流 | 验收结论 |
| --- | --- |
| R4 短文列表 | `reading_page.dart` 改为 `ConsumerStatefulWidget`：CEFR 种类 >1 才出筛选，`filterReadings → rankReadings → visibleReadings` 排序分页，12 篇起「再看 N 篇」；显示已学进度、已练习/未练习、当前项「正在读」；错误/空态统一 `_StatusView` |
| R5 正文与设置持久化 | 文章头 chips（话题/CEFR/分钟/重点词）、token 已学金色实线/未学虚线、图例、中英对照与 0.9/1/1.1/1.22/1.36 五档字号；偏好写入 `AppSettings.readingFontIndex/readingBilingual`，旧 JSON 缺字段回落默认值 |
| R6 查词弹层 | `reading_lookup_sheet.dart`：移动抽屉 / 桌面有界弹层，缩略图 + 词形 + IPA + `AudioBar` 发音 + 释义 + 已学态 + 查看词卡；ESC/点外部关闭，语义标签用词形而非 id |
| R7–R8 判断题与记录 | `reading_quiz_view.dart` 单选锁定、正确/误选/其余三态与即时解析，三档结果文案 + 轮次 + 重练；`reading_quiz_logic.dart` 过滤无效题并只写 `drills["read:<id>"]`（n+1、c+全对 1/0、last），不写 cards/days/mistakes |
| R9 本地化/空态/回归 | 新增 `t.reading.*` 中英词条并回填全部 UI 文案（仅 `字⁻/字⁺` 符号保留）；空态/错误态/重试/返回今日齐备；两端 ContentWidth + 约束长标题，无溢出；全仓 analyze 0 issue |

#### 15.2 测试矩阵
| 包 | 用例数 | 变化 |
| --- | --- | --- |
| packages/core | 62 | 既有兼容性用例补阅读设置默认值与往返断言 |
| packages/network | 42 | — |
| packages/storage | 35 | — |
| packages/ui_kit | 40 | — |
| packages/feature_today | 80 | — |
| packages/feature_atlas | 24 | — |
| packages/feature_learn | 4 | — |
| packages/feature_practice | 44 | — |
| packages/feature_galaxy | 60 | — |
| packages/feature_me | 19 | — |
| packages/feature_books | 22 | — |
| packages/feature_reading | 25 | +19 筛选/排序/分页/推荐/练习态 + 结果分档/drills/反馈 |
| apps/mobile | 7 | — |
| apps/desktop | 1 | — |
| **合计** | **465** | 批次 4 的 446 → 465 |

> 终验：全仓 `flutter analyze --no-pub` No issues；14 包/宿主 465 条测试全绿。

#### 15.3 构建与遗留
| 目标 | 命令 | 结果 |
| --- | --- | --- |
| macOS（desktop，debug） | `flutter build macos --debug --no-pub` | ✓ `word_atlas_desktop.app`（链接阶段仅 Metal toolchain 路径 warning） |
| Android（mobile，release） | `flutter build apk --release --no-pub` | ✓ `app-release.apk`（62.6MB，50.7s） |

遗留：
- 生成物 `*.g.dart` / `*.freezed.dart` 不入 Git；跨工作副本后需 `flutter pub get --offline` → `dart run slang`（localization）→ `dart run build_runner build --delete-conflicting-outputs`（core/feature_reading）再 analyze。
- 英美变体表 197 条仍需业务数据补全；Android §8 / iOS §13 真机压测待执行；Web 平台属产品决策。
- 短文正文仍走远程静态 JSON；离线短文包与阅读活跃度统计未纳入本批。

---

## 16. 2026-12-02 批次 6 验证（英美变体表 / 双端真机压测 / PC 对齐）

#### 16.0 进度总览（含批次 5 回挂）
| 任务 | 状态 | 证据 |
| --- | --- | --- |
| 批次 5 Reading R4–R9 | ✅ 已完成 | commit `cd7435c`；465 条测试、macOS/Android 构建通过；§15 |
| 英美变体表补全 | ✅ 已完成 | 197 → 395 条（线上原表 256 + 规则补全 139）；feature_practice 48 条测试 |
| Android §8 五场景 | 进行中 | 物理机 23113RKC6C / Android 16；报告生成后回填 §16.2 |
| iOS §13 六场景 | 受阻/部分 | 物理机锁屏导致 DDI 挂载失败；已改用 iPhone 17 Pro / iOS 27.2 模拟器，UI 自动化待 macOS 辅助功能/屏幕录制授权；报告 `docs/qa/ios-audio-stress-2026-12-02.md` |
| PC 端与 mobile 对齐 | ✅ 已完成 | desktop router/DI 契约 + widget 冒烟 14 条全过、macOS debug 构建成功；报告 `docs/qa/desktop-parity-2026-12-02.md` |
| Practice `ref.listen` 位置修复 | ✅ 已完成 | `practice_page.dart` 偏好监听从 `initState` 移入 `build`，避免 Riverpod 3 debug 断言异常 |

#### 16.1 英美变体表
- 数据来源：线上 `https://0xlei.tech/words/assets/Practice-DM6qrVNA.js`（HTTP 200，38649 字节）中 `new Map(...)` 构造的私有映射；按 `英式/美式` 模板串 152 条 + 26 个词根的四种词形 104 条提取，去重后 **256 条线上原表**。详见 [research/practice-reading.md](research/practice-reading.md) §8。
- `kPracticeVariantPairs` 从 197 条扩到 **395 条**：线上原表 256 条全量覆盖，另有 139 条为历史内置 + 规则补全（明确标注非线上原表）。跨表冲突 0、自映射 0、非小写 0、空串 0。
- 双向归一：`colour/color`、`organise/organize`、`centre/center`、`travelling/traveling` 均归一到同一 key；整句判定 `I colour the picture` vs `I color the picture` 全对且变体词 `variant:true`，普通错词仍判 `wrong`。
- `flutter analyze --no-pub packages/feature_practice/lib packages/feature_practice/test` → No issues；`flutter test --no-pub`（feature_practice）→ 48/48 全绿（44 → 48）。

#### 16.2 Android 真机压测
TBD

#### 16.3 iOS 后台音频压测（模拟器，物理机受阻）
- 物理机：iPhone 11 / iOS 27.2.1（无线连接、配对、开发者模式已开）。`flutter build ios --release --no-pub` 成功（`Runner.app` 21.6MB）。
- 硬阻塞：设备锁屏（`passcodeRequired=true`）导致 Developer Disk Image 无法挂载（`CoreDeviceError 12040/10003`），`flutter install` / `flutter run` / 截图 / 日志均失败，必须人工解锁。
- 已改用 iPhone 17 Pro / iOS 27.2 模拟器 `QA-iPhone17Pro-iOS272`（UDID `6A29CC5B-6AF5-4165-A9F8-8064818E6751`），Profile 不支持、改 debug 启动；截图可用。
- 剩余阻塞：macOS 辅助功能/屏幕录制权限未授权，GUI 自动化（进入书房→章节→朗读、锁屏、前后台切换）暂未执行。
- 静态基线复核通过：`UIBackgroundModes=audio`、`plutil` OK、`AudioPlayer(handleInterruptions:false)`、`AudioSessionCoordinator` 中断单一源、锁屏元数据与 seek 链路自洽。
- 报告：[qa/ios-audio-stress-2026-12-02.md](qa/ios-audio-stress-2026-12-02.md)。**不把未执行的 GUI 场景写成通过**。

#### 16.4 PC 端与 mobile 对齐
- 宿主层：routes/router 逐行一致；shell 差异为预期（Sidebar vs tabbar）；`@InjectableInit(rootDir: '../..')` 已对齐，两端 `di.config.dart` 生成物一致。
- 新增 `apps/desktop/test/router_paths_test.dart`，锁定 `/atlas?view=galaxy`、`/galaxy` 重定向、`/read|/me|/practice`、`/learn`、`/atlas?level=B1` 与 mobile 同契约。
- `di_smoke_test.dart` 补齐 Dio/AtlasApi/BooksApi/ReadingApi 注册与 URL 构造校验；新增 `app_shell_smoke_test.dart` 覆盖 MainShell、书房短文列表/文章页、图鉴/我的、`/learn`、变体表 ≥395 条。
- 结果：`flutter analyze --no-pub apps/desktop` No issues；desktop 测试 14/14 全绿；`flutter build macos --debug --no-pub` 成功。
- 报告：[qa/desktop-parity-2026-12-02.md](qa/desktop-parity-2026-12-02.md)。业务数据仍为本机 SharedPreferences，不涉及跨设备同步。

#### 16.5 当前全仓回归
- `flutter analyze --no-pub` → No issues。
- 14 包/宿主测试合计 **482 条全绿**（批次 5 的 465 → 482；feature_practice 48、apps/desktop 14）。
- macOS debug 构建复验成功（`word_atlas_desktop.app`）；Android release APK 复验成功（62.6MB，47.3s）。

#### 16.6 验收结论（当前批次进行中）
- 已完成：英美变体表补全、PC 对齐、Practice `ref.listen` 位置修复、iOS 静态核验与模拟器接入。
- 待回填：Android §8 五场景真机报告；iOS 模拟器 GUI 场景（待 macOS 权限授权）；物理机锁屏解除后可重试真机场景。
- 底线：所有未执行或部分执行的压测场景均如实标注，未写成通过。

---

## 17. 2026-12-02 批次 7 验证（Android release 权限 / Reading 离线包 / 阅读活跃度 / git submodule）

#### 17.0 总览
| 项 | 状态 | 证据 |
| --- | --- | --- |
| Android release `INTERNET` | ✅ | `apps/mobile/android/app/src/main/AndroidManifest.xml` 补权限；`aapt dump badging` 输出 `uses-permission: name='android.permission.INTERNET'`；报告 [qa/android-release-internet-2026-12-02.md](qa/android-release-internet-2026-12-02.md) |
| Reading 离线短文包 | ✅ | `packages/network/lib/src/impl/reading_asset_cache.dart`、`reading_offline_manager.dart`；`RemoteReadingSource` 本地回退；两宿主 DI 接通；11 条新测试 |
| 阅读活跃度统计 | ✅ | `packages/core/lib/src/study/reading_stats.dart` + 16 条测试；`packages/feature_me/lib/src/reading_activity_section.dart` |
| git submodule | ✅ | `.gitmodules` 指向 `https://github.com/designfuchen/word-atlas.git`；gitlink mode `160000`、commit `c7bc4eef9fd93a09e84be584044ec441bac0b47b`；`git submodule status` 与 docs 记录一致 |

#### 17.1 Android release APK（本地 NTFS 快照法）
- 缺陷：release manifest 缺 `INTERNET`，正式包无法加载 Books/Reading/Atlas 远程静态 JSON；debug/profile 已有该权限。
- 构建：`git archive HEAD` 导出到本地 NTFS `C:\Users\lee\AppData\Local\Temp\wa-release-internet-2026-12-02`，补齐 35 个被 `.gitignore` 排除的生成文件与修复后的 manifest；`flutter pub get --offline`、`flutter analyze --no-pub` No issues；`flutter build apk --release --no-pub` 耗时 306s。
- 产物：`app-release.apk` 62,647,856 字节（59.7MB）。`aapt dump badging`（build-tools 36.0.0）确认 `INTERNET` 权限存在且合并后仅 1 次。
- 边界：未加入任何临时 harness 或正式导航；真机 §8 五场景仍待人工执行，未写成通过。

#### 17.2 Reading 离线包 / 阅读活跃度
- 缓存：`ReadingAssetCache` 纯 Dart，路径 `reading/<id>.json`，id 白名单 `^[a-z0-9][a-z0-9_-]*$` 且禁 `..`，下载失败静默返回 null，同 id 并发去重，`stats/delete/clear/cachedIds`。
- 离线包：`ReadingOfflineManager.ensureOfflinePack(ids, onProgress)` 汇总成功/失败与字节数，单篇失败不整体抛出；`coverage/isCached/cachedIds/deletePack/clearAll`。
- 回退：`RemoteReadingSource` 加可选 `ReadingAssetCache` 参数；在线失败时用 `ReadingDetailDto.fromJson` 读本地 JSON 命中则返回；内存缓存与 `invalidate` 语义不变。两宿主 DI 均传 `appLocator<ReadingAssetCache>()` 使其生效。
- UI：短文列表「离线包」入口 + 下载进度条/失败提示，已缓存文章显示离线角标；`t.reading.offline*` 4 条中英词条。
- 统计：`computeReadingStats` 忽略非 `read:` 前缀、`n<=0`、`last<=0` 的脏记录；`c` 夹到 `[0,n]`；活跃天按本地日历日去重；连续活跃今天未练但昨天练过不断签；未来时间戳不计入活跃/连续但计入累计；分档 0 / 1–2 / 3–5 / 6+ 篇。Me 页统计卡复用 `StatCard` / `RingProgress` / `SectionHeader`；`t.me.reading*` 14 条中英词条。

#### 17.3 git submodule
- 命令：`git submodule add https://github.com/designfuchen/word-atlas.git reference/word-atlas`。
- 沙盒预演确认（隔离目录）：对已存在的子仓走 `Adding existing repo`，不联网 clone；生成 `.gitmodules`，gitlink mode `160000`；子仓 `.git` 仍为真实目录（未迁移到主仓 `.git/modules`）；提交后 `git status` 干净。
- 真实仓库执行结果一致；固定 commit 与 `docs/configuration.md`、`docs/decisions/licensing.md` 记录一致。`.gitignore` 已移除 `reference/` 整目录忽略，只保留 `reference/.DS_Store`；其余生成文件/锁文件策略不变。

#### 17.4 全仓回归
- `flutter analyze --no-pub` → No issues found!
- 逐包 `flutter test --no-pub <pkg>/test/` → 14 个测试目录全绿，合计 **510 条**（批次 6 的 482 → 510）：desktop 15、mobile 7、core 78、atlas 24、books 22、galaxy 60、learn 4、me 19、practice 48、reading 25、today 80、network 53、storage 35、ui_kit 40。
- 新增回归测试 `apps/desktop/test/reading_offline_first_paint_test.dart`：离线角标磁盘扫描不得进入 `ReadingController.build` 等待链，否则共享盘上短文列表首屏一直停在加载态；已验证修复。
- 遗留：Android §8 / iOS §13 真机压测仍待设备与 macOS 权限；Web 平台为产品决策；跨副本构建仍需按 `.gitignore` 注释顺序重建生成文件。

---

## 18. 2026-12-02 批次 8 验证（Reading 容量治理 / 备份兼容 / CI 自检）

#### 18.0 总览
| 项 | 状态 | 证据 |
| --- | --- | --- |
| Reading 离线缓存容量治理 | ✅ | `ReadingAssetCache` 双上限 + LRU + 扩容/回落；`ReadingOfflineManager` 批量下载前扩容；16 条新测试 |
| 备份 JSON 兼容性 | ✅ | 按参考仓库真实 v2 schema 导入/拒绝零改动；导出补 `version`/`exported` 且 `session:null`；17 条新测试 |
| Release CI 自检 | ✅ | `.github/workflows/ci.yml` + `scripts/test_release_notes.py` 8 条端到端测试；修复发布说明首个无正文 commit 被丢弃的 bug |
| 全仓回归 | ✅ | `flutter analyze --no-pub` No issues；14 个测试目录 543 条全绿 |

#### 18.1 Reading 容量治理
- 默认上限 100 篇 / 16MiB；`capacity` 快照只读暴露；`ensureOfflinePackCapacity(articles, estimatedBytesPerArticle: 64KiB)` 只增不减且幂等；`restoreDefaultCapacity({deleteOverflow})` 回落构造默认值。
- LRU 以文件 mtime 为访问时间：`fetchArticle` 磁盘命中刷新，`exists` 不刷新。下载落盘后 `_prune(protectId: id)` 按最旧优先淘汰，刚写入文章受保护；单篇超限仍保留该篇、淘汰其它文章；删除失败静默跳过。
- `ReadingOfflineManager.ensureOfflinePack` 下载前预留容量；`clearAll()` 清空后复位；`deletePack` 只删单篇不复位。
- 16 条测试覆盖篇数/字节淘汰、LRU 刷新、`exists` 不刷新、protectId、单篇超限、非法 id、扩容幂等、restore 两模式、manager 集成与统计一致性。network 测试 53 → 69。

#### 18.2 备份兼容性
- 取证来源：`reference/word-atlas/src/store/store.ts` 的 `exportBackup()` / `importBackup()` 与 `import-backup.test.ts`。
- `importBackup` 现在校验：外层 `app` 存在则必须为 `word-atlas`，外层 `version` / `progress.version` / 每个 `progresses.*.version` 存在则必须为 2；字段缺失仍兼容旧 Flutter 备份。所有校验先于状态提交，拒绝时 `_progress` / `_settings` / `_importedDatasets` / 写盘全部不变。
- 空分组备份 `{"progresses":{}}` 也按拒绝处理；`grouped_backup_test.dart` 的旧断言同步改为「失败导入不改变计数」。
- `exportBackup()` / `exportAllBackups()` 保留 `exportedAt`，新增 `version: 2` 与 `exported`，并把 `progress.session` 置 null。未增加 datasetId 匹配拒绝（分组/切库场景仍按 Flutter 既有语义）。
- 17 条新测试含参考仓库 v2 fixture、旧备份兼容、三类版本拒绝零改动、分组内坏版本整包拒绝、导出可被本 store 回导。storage 测试 35 → 52。

#### 18.3 CI 自检与发布说明修复
- `.github/workflows/ci.yml`：push `main` / PR 触发，运行 `scripts/test_release_notes.py` 8 条端到端测试，并用 `npx js-yaml` 校验 `release.yml` / `ci.yml` / `wa-bootstrap/action.yml`，再检查 `release.yml` 关键字段与 `${{ }}` 配对。
- 修复 `scripts/release_notes.py::git()`：不能用 `str.strip()`，否则 `\x1e` / `\x1f` 被当作空白剥掉，区间内最早的无正文 commit 会静默消失；改为 `rstrip('\n')`。测试夹具故意保留无 body 的 `feat` / `docs` commit 以锁住该回归。
- 8 条 Python 测试覆盖三类 commit 归类、上一 tag 排除、构建/签名表、附件表与 SHA256。

#### 18.4 全仓回归
- `flutter analyze --no-pub` → No issues found!
- 逐包 `flutter test --no-pub` → 14 个测试目录全绿，合计 **543 条**（批次 7 的 510 → 543）：desktop 15、mobile 7、core 78、atlas 24、books 22、galaxy 60、learn 4、me 19、practice 48、reading 25、today 80、network 69、storage 52、ui_kit 40。
- 遗留：Android §8 / iOS §13 真机压测仍待设备与 macOS 权限；Web 平台与字体/插画授权为产品决策；datasetId 跨库导入策略、core 层直接 `fromJson` 的版本校验仍待单独评估。

---

## 19. 2026-12-03 批次 9 验证（跨库导入修复 / 进度版本门禁 / Release 预发布）

#### 19.0 总览
| 项 | 状态 | 证据 |
| --- | --- | --- |
| 单库导入跨词库丢数据 | ✅ 已修 | `LocalProgressStore.importBackup` 单库分支对齐 `datasetId`；`packages/storage/test/backup_dataset_alignment_test.dart` 12 条 |
| 跨库导入提示 | ✅ | `inspectBackup` + `BackupInspection`（只读预览）；`decideBackupImport` 纯函数 + 11 条测试；`data_section.dart` 弹窗确认 |
| 进度 schema 版本门禁 | ✅ | `packages/core/lib/src/domain/progress_guard.dart` + 30 条测试 |
| Release 预发布 tag | ✅ | `release.yml` 在 tag 含 `-` 后缀时自动 `prerelease=true`；`docs/release.md` 同步 |

#### 19.1 跨词库导入丢数据（真实缺陷）
- 复现条件：单库备份**不含 `settings` 段**时，`_progress` 被整体替换为备份内容，`progress.datasetId` 变成来源词库，而 `settings.dataset` 仍指向用户当前词库。
- 后果：`saveProgress` 写入 `word-atlas:v2:<来源词库>`，下次启动 `load()` 读 `word-atlas:v2:<当前词库>` —— 导入进度在重启后消失，同时来源词库原有进度被覆盖。
- 修复：单库导入一律并入当前词库。`currentDatasetId` 在提交前捕获，`_progress = progress.copyWith(datasetId: currentDatasetId)`；备份 settings 采纳但 `dataset` 字段保留当前值，保证写盘键与启动读盘键一致。
- 回归保护：12 条测试覆盖无 settings / 有 settings / 同库 / 分组 / 拒绝零改动，并直接断言 `SharedPreferences` 中目标键写入、来源键未被改动。

#### 19.2 只读预览与确认判定
- `LocalProgressStore.inspectBackup(String json)` 返回 `BackupInspection`：`kind`（invalid/single/grouped）、`sourceDatasetId`、`cardCount`、`datasetIds`（排序）、`datasetMismatch`。与 `importBackup` 共用 `_parseBackup` 校验口径，全程只读。
- `decideBackupImport(BackupInspection)` 抽出为纯函数（`packages/feature_me/lib/src/settings/backup_import_decision.dart`），把「拒绝 / 需确认 / 直接导入」三分支从 widget 中解耦，可用 `package:test` 直接覆盖，无需 widget 测试基建。
- `data_section.dart` 导入流程：非法 → 直接报错；跨库单库 → `AlertDialog` 展示「来源词库 → 当前词库」；取消则不导入不提示；分组与同库沿用原流程。
- 文案：`t.me.backupDatasetMismatchTitle/Body/Confirm/Cancel` 中英双语，`dart run slang` 已重新生成。

#### 19.3 core 进度 schema 门禁
- `progress_guard.dart` 提供 `kProgressSchemaVersion`、`ProgressVersionStatus`、`progressVersionStatus`、`isSupportedProgressJson`、`isSupportedSettingsJson`、`tryParseProgress`、`tryParseAppSettings`。
- 规则：缺 `version` 视为旧格式兼容；`version == 2` 支持；`> 2` 判为 `unsupportedNewer`；`< 2` 或非整数判为 `malformed`；解析异常一律返回 null 不抛出。
- 未改动 `Progress.fromJson` / `AppSettings.fromJson` 既有默认值兼容语义。
- 30 条测试覆盖 v3/v1/v0/字符串版本、无版本旧格式、非 Map、空 Map 默认值、往返一致、未来版本 + 未知字段、确定性。
- 接入状态：批次 10 已完成接入——`packages/storage/lib/src/local_progress_store.dart:146,166,208,272` 用 `progressVersionStatus` / `tryParseProgress`；`packages/feature_me/lib/src/me_controller.dart:241` 调 `backupVersionStatus`，`unsupportedNewer` 返回 `-3`；`packages/feature_me/lib/src/settings/backup_version.dart` 有分组 worst 判定。旧表述「尚未接入」是文档过时描述，不是待办。

#### 19.4 Release 预发布支持
- `release.yml` 的 `prepare` 步骤：`push` 事件下若 `VERSION` 含连字符后缀（`v1.0.0-rc.1` / `v1.0.0-beta.2`），`prerelease` 自动置 `true`，不会被标记为 Latest。
- 版本正则本就允许 `[-+]` 后缀，无需放宽；`--build-name` 直接使用该版本号。
- 用途：用 `v1.0.0-rc.1` 完整跑一次三平台构建与发布说明，验证流水线而不会误发正式版。

#### 19.5 全仓回归
- `flutter analyze --no-pub` → No issues found!
- 逐包 `flutter test --no-pub` → 14 个测试目录全绿，合计 **596 条**（批次 8 的 543 → 596）：core 78 → 108、storage 52 → 64、me 19 → 30，其余目录不变。
- 遗留：Android §8 / iOS §13 真机压测仍待设备与 macOS 权限；`load()` 门禁接入与 Web 平台、字体/插画授权仍未处理。

## 20. 2026-12-03 批次 10 验证（进度只读保护 / 更新版本导入提示 / 三平台构建目录修复）

承接 §19 遗留的「`load()` 门禁接入」与「`_backupKind` 区分更新版本」，并把 §19 未完成的 Release 流水线失败定位到真实原因。

#### 20.1 只读保护能力（core）
- 新增 `packages/core/lib/src/domain/progress_readonly.dart`：`ProgressReadOnlyReason { none, newerVersion, malformed }` 与 `abstract interface class ProgressReadOnlyGuard { progressReadOnlyReason, discardReadOnlyProgress() }`。
- 刻意不进 `ProgressStore`：该端口语义是读写，塞入只读会让全仓 fake 连锁改动；改为可选能力，用 `store is ProgressReadOnlyGuard` 探测，未实现方无感（`packages/core/lib/core.dart` 追加 export）。

#### 20.2 存储层接入（storage）
- `LocalProgressStore implements ProgressStore, ProgressReadOnlyGuard`；`initialize()` / `switchDataset()` 改用 `tryParseProgress` / `tryParseAppSettings`，并用 `progressVersionStatus` 对磁盘原文判定 `_readOnly`。
- 只读期间磁盘**逐字节零改动**：`saveProgress` / `saveSettings` / `clear` / `importBackup`（含分组）全部短路，`switchDataset` 不回写当前词库键；只读标志按「当前打开词库」维度在每次切换时重算。
- 高版本数据不塞进当前模型：内存保持 `const Progress()`，避免 UI 展示半截数据再被写回。
- `discardReadOnlyProgress()` 只清标志不落盘，把「是否覆盖」的决定权留给用户。
- 新增 12 条测试（`packages/storage/test/progress_readonly_test.dart`）：v3 判只读、只读下四条写路径零改动（含重启后原文逐字节比对）、跨词库切换不回写、切到可读词库后回落 `none`、畸形版本、v2 正常载入、无版本旧格式兼容、能力可被探测。

#### 20.3 只读状态与导入提示（feature_me / localization）
- `me_controller`：新增 `progressReadOnlyReason` 与 `discardReadOnly()`；因 `ProgressReadOnlyGuard` 与 `ProgressStore` 是两条独立接口，Dart 不做类型提升，统一经 `_readOnlyGuard()` 显式转换。
- `data_section.dart`：数据区顶部常驻 `_ReadOnlyBanner`（金色描边 + 锁图标），说明「由更新版本写入」或「文件无法解析」，并提供「以当前版本覆盖」二次确认。设计取舍：沉默的只读比报错更危险——用户会以为新学的词已保存。
- 导入新增版本门禁：`backupVersionStatus(String)` 从原文判定（单库看 `progress`，分组看 `progresses` 并取最严重者）；`decideBackupImport(info, version:)` 新增 `rejectNewer`；controller `importBackup` 同一道门禁返回 `-3`，防止绕过 UI 直接导入降级覆盖。
- `backupSchemaVersion(String)` 供弹窗填 `{version}` 占位；slang 占位符按仓库惯例用 `replaceAll`，非函数调用。
- 新增词条（中英各 5 条）：`t.me.progressReadOnlyTitle/Newer/Malformed/Discard/DiscardBody`、`t.me.backupFromNewerTitle/Body`。
- 新增 22 条测试：`backup_version_test.dart` 13 条、`backup_import_decision_test.dart` +5 条、`import_backup_version_gate_test.dart` 4 条（含 v3 备份返回 `-3` 且 `SharedPreferences` 无键写入）。

#### 20.4 Release 流水线失败的真实原因
- run `47014720931`（`v1.0.0-rc.1`）verify 失败：`atlas_flow_test.dart` 依赖 1.4G 的 `reference/word-atlas` submodule，CI 不拉取即 `StateError`。改为缺失时显式 `skip` 并说明原因（本地初始化子模块后仍跑真实回归）。
- run `47017513256`（`v1.0.0-rc.2`）verify 通过，但三个构建 job 全部失败：`Target file "lib/main.dart" not found`。根因是 `windows` / `macos` / `android` 的 Build 步骤都在仓库根执行 `flutter build`，而应用位于 `apps/desktop` / `apps/mobile`；macOS 那条「历史 AOT 工具链问题」的 warning 属误判，debug 兜底同样找不到 `main.dart`。
- 修复：三个 Build 步骤统一 `cd` 进应用目录构建、回到 `$ROOT` 再写 `dist/*.meta`，并加 `--no-pub`（bootstrap 已在根完成 workspace `pub get`）。

#### 20.5 全仓回归
- `flutter analyze --no-pub` → No issues found!（43.8s）
- 逐目录 `flutter test --no-pub` → 14 个测试目录全绿，合计 **630 条**（批次 9 的 596 → 630）：storage 64 → 76、me 30 → 52，其余不变。
- `python scripts/test_release_notes.py` → 8 条全绿（含三份 workflow YAML 结构校验，`release.yml` 改动后仍通过）。
- 遗留：Android §8 / iOS §13 真机压测仍待设备与 macOS 权限；`exportAllBackups` 会把 v3 键原样导出（导入端已能识别并拒绝）；Web 平台与字体/插画授权仍属产品决策。

#### 20.6 Release 流水线实跑结果（v1.0.0-rc.3）
- tag `v1.0.0-rc.3` 推送后 GitHub Actions run `47021621193`：六个 job 全部 success（解析发布元数据、静态分析与全仓测试、构建 Windows/macOS/Android、生成发布说明并创建 Release）。
- Release `v1.0.0-rc.3` 标记为 **prerelease=true**、非草稿，附 4 个产物：`word-atlas-android-1.0.0-rc.3.apk`（62,729,860 字节）、`word-atlas-macos-1.0.0-rc.3.zip`（21,023,434 字节）、`word-atlas-windows-1.0.0-rc.3.zip`（13,510,265 字节）、`SHA256SUMS.txt`。
- 对照：rc.1（run `47014720931`）verify 失败于 submodule 依赖；rc.2（run `47017513256`）verify 通过但三平台构建因工作目录错误失败；rc.3 证明 §20.4 两处修复生效。
- CI（main）run `47021588552` 同步 success。
- `SHA256SUMS.txt` 已核对（发布资源 id `825279859`）：Android `fd1847396aae8e71c50161b5051d541c422377f28cda1e13bbaeef706c493c13`、macOS `dae8b37d47868bba068083a029637e26735fe9025a3b1e7ad2b8c5b28d828c59`、Windows `e320b58fc4f8dab00bd08b6de1fb77e25cda1bfc16acd3bd632b1508198d47a2`。


## 21. 2026-12-03 批次 11 验证（macOS PC 环境 / 备份门禁 / 只读横幅测试）

本批在 macOS 工作副本执行：Android 物理机在线，iOS GUI 权限仍未授予。承接 §18 的候选，先做不依赖 GUI 的备份可用性与测试基建，同时由独立 agent 跑 Android 真机压测。

#### 21.1 分组备份跳过不可支持词库键
- `LocalProgressStore.exportAllBackups()` 对每个 `word-atlas:v2:<datasetId>` 原文先用 `progressVersionStatus` 判定：仅导出 `supported`（v2）与 `legacyNoVersion`（缺 version 的旧格式）；`unsupportedNewer` / `malformed` / 非 Map / `Progress.fromJson` 抛错一律跳过并记录原因。
- 导出 JSON 新增自包含元信息 `skippedDatasetIds` / `skippedReasons`（取值 `unsupportedNewer` / `malformed` / `parseFailed`）；store 提供只读访问器 `lastExportSkippedDatasetIds` / `lastExportSkippedReasons`。导入端忽略未知顶层字段，兼容既有备份。
- 原有 `app/version/exported/exportedAt/kind/settings` 与 `session: null` 契约不变；导出全程只读 prefs，磁盘原文零改动。
- UI（`data_section.dart`）：全部键被跳过时不再保存无法导入的文件，给出错误提示；部分跳过时保存成功并提示跳过数量。新增 `t.me.backupAllNoneExported` / `backupAllPartialSkipped` 中英词条，占位符仍用 `replaceAll('{n}')`。
- 7 条新增测试直接断言真实 `SharedPreferences` 键与原文快照，覆盖 v2/v3/畸形版本/非法 JSON/旧格式/导入回环/反向拒绝。

#### 21.2 只读横幅 widget 测试与 MeActions 生命周期
- `feature_me` 新增 `flutter_test` dev 依赖；新增 5 条 `testWidgets`，通过 fake `ProgressStore + ProgressReadOnlyGuard` 覆盖 newerVersion / malformed / none 三态文案、二次确认→确认解除、取消不改状态。未引入新测试框架，未硬编码文案。
- 测试暴露 `MeActions` 是 autoDispose 且全仓仅 `ref.read(notifier)`：二次确认跨帧 await 后 notifier 可能被回收，`_refresh()` 抛 `UnmountedRefException`。修复为 `MeActions.build()` 调 `ref.keepAlive()`，并把只读原因提升为 provider state（`ProgressReadOnlyReason`），`DataSection` 改为 `ref.watch(meActionsProvider)`；`_refresh()` 仅在原因变化时同步 state。测试中的 keepAlive 订阅绕过已移除。
- 注：最初怀疑「确认后横幅不消失」是身份比较 bug，经复现确认是测试夹具未镜像真实祖先（真实 MePage watch meStatsProvider），已更正；上述改动只针对真实的生命周期隐患。

#### 21.3 跨平台仓库治理
- 新增根 `.gitattributes`：文本按 LF 入库，`*.bat` / `*.cmd` 保留 CRLF，二进制资源声明 `binary`；消除 Windows/macOS 切换时的整文件换行噪声。
- 恢复 `apps/mobile/android/gradlew` 可执行位（`100755`），`docs/configuration.md` 补换行符与可执行位约定。

#### 21.4 全仓回归
- `flutter analyze --no-pub` → No issues found!
- 14 个测试目录全绿，合计 **642 条**（批次 10 的 630 → 642：storage 76 → 83、me 52 → 57）。
- macOS（PC 宿主）desktop 测试 15/15 通过，路由/深链/Practice 395 条变体表复用正常。
- Android 真机压测已执行缩短版并产出 `docs/qa/android-audio-stress-2026-12-03.md`：物理机 23113RKC6C / Android 16，临时 harness 直达 ChapterPage（事后已删除，不构成正式导航）。INTERNET / FOREGROUND_SERVICE 权限在 APK 与设备安装后均确认 granted。
  - §8.1 锁屏（5min/30min）：前台服务 `isForeground=true types=0x2`、通知存续、单条 AudioService wakelock 通过；但 DEF-01「PLAYING 且持锁却无 AudioTrack/解码、句子停在 3/46」需人工复核。
  - §8.2 暂停（5min/1h）：暂停瞬间退出前台 + wakelock REL + PAUSED 通过；静置中媒体会话自行回到 PLAYING，而 Android 16 以 `uidState=LAST` / `code: DENIED` 拒绝 FGS 重启（DEF-02），判定失败/待人工。
  - §8.3 划掉最近任务：HOME 与卡片识别完成，MIUI 卡片无法用 adb swipe 稳定划掉，`onTaskRemoved` 未捕获，需人工。
  - §8.4 becoming noisy：真机未执行，静态订阅路径核对通过，四项真机判定待人工。
  - §8.5 低电量（4min/10min）：前台服务持续、通知存续、电量无异常通过；进度与通知未人工观察。
  - 两处缺陷迹象均不作为已确认产品缺陷提交修复：`pause()` 已用 `_generation++` 阻断句间推进的迟到恢复，DEF-01/02 需在正常 UI 入口与无 REMOTE_SUBMIX/音量键噪声环境下复现后再定位。
- iOS §13 与 Web/素材授权仍阻塞或属产品决策。

## 22. 2026-12-03 批次 12 验证（Books 入口 / PC 业务闭环 / 主题对齐 / 模拟器与真机复核）

本批把 §21 的「Books 正常导航入口」与「PC 端业务/UI 对齐」做实，并按用户要求用 iOS 模拟器替代真机做可覆盖的 UI 冒烟；Android 侧先在干净 Android 15 模拟器复现并修复 DEF-01/DEF-02，再用 MIUI 物理机正常入口复核。

#### 22.0 总览
| 项 | 状态 | 证据 |
| --- | --- | --- |
| Books 正常导航与深链 | ✅ | `BooksView` + 书房内嵌 + `/books` 系列路由；两端路由契约测试 |
| 备份文件选择器 | ✅ | 桌面/移动真实实现 + DI + macOS entitlement；取消保存不再误报成功 |
| PC 主题/窗口对齐 | ✅ | Sidebar 令牌、1440 内容宽、焦点保护、macOS `Word Atlas` 900×600 |
| 共享 UI 平台适配 | ✅ | 词卡桌面 Dialog + Esc；Learn 键位角标/Esc/i18n |
| iOS 模拟器验证 | ✅（有限） | 五 tab/书房/词卡/学习页冒烟通过；§13 六场景全部待真机 |
| Android DEF-01 | ✅ 已修 | 根因 `await play()` 时序；模拟器 + 真机句子 1→17→31→46 |
| Android DEF-02 | ✅ 已修（缩短版） | 暂停 3 min 保持 PAUSED；恢复 PLAYING + FGS 正常 |
| 阅读页英文不可见 | ✅ 已修 | `RichText` 补 `onSurface`；真机截图复验 |
| 全仓回归 | ✅ | analyze 0 issue；14 目录 **651** 条全绿；macOS/iOS 模拟器/Android 构建通过 |

#### 22.1 Books 正常导航入口
- `feature_books` 抽出无 Scaffold/AppBar 的 `BooksView`，`BooksPage` 变为薄壳；`ReadingPage` 的 `_BooksPlaceholderTab` 删除，第二子 tab 直接 `const BooksView()`，解决「书房建设中」死胡同且无双层 AppBar。
- 两端 `routes.dart` 新增 `BooksRoute`，`router.dart` 注册 `/books`（fullMatch）、`/books/:id`（fullMatch）、`/books/:id/chapter/:chapter`；`BookDetailRoute`/`ChapterRoute` 构造时补 `rawPathParams`，builder 用 `argsAs(orElse:)` 同时兼容应用内 args 与深链路径参数；`/read?tab=books` 通过 `DefaultTabController.initialIndex` 一次性生效。
- 两端 `router_paths_test.dart` 各 +3 条契约（路径/参数、命名路由展开、query 透传）；mobile 10/10、desktop 21/21、feature_reading 25/25、feature_books 22/22。

#### 22.2 备份文件选择器与依赖兼容
- 桌面 `DesktopFilePicker` 用 `file_picker` 原生对话框导入/保存；移动 `MobileFilePicker` 写入应用文档目录 `backups/` 后经 `share_plus` 分享；两端 `di.dart` 显式注册，`di_smoke_test` 断言实例类型。
- `BackupFilePicker.saveJson` 改为 `Future<bool>`：桌面保存对话框取消返回 false，`data_section` 与 `exportTemplate` 不再误报「已保存」。
- 依赖兼容（真实构建阻塞）：`file_picker 11.0.3` 的 Android 插件在 AGP 9 + `android.builtInKotlin=false` 下不编译 Kotlin，报 `FilePickerPlugin` 找不到；升级 `file_picker 13.3.2`，并把 `share_plus` 12.0.2 → 13.3.1（win32 ^6）以解决 Windows 侧 `win32 ^5/^6` 冲突。升级后首次 Gradle 增量缓存仍失败（`SharePlusPendingIntent` 未解析），`flutter clean` 后重建成功。
- macOS 沙盒补 `com.apple.security.files.user-selected.read-write`，`Podfile.lock` 增 `file_picker` pod；`flutter build macos --debug` 产出 `Word Atlas.app`。

#### 22.3 桌面主题/窗口与共享 UI
- `apps/desktop/lib/src/shell.dart`：侧栏背景 `surfaceContainerHighest`（AppTheme 映射 palette.card）、选中态 `navigationBarTheme.indicatorColor`（palette.accentSoft）、标签 `labelLarge`；内容宽度 1320 → 1440；`_isEditableFocused()` 在输入框聚焦时短路 Ctrl/⌘+1–5、Ctrl/⌘+B、Alt+S。新增 3 条 widget 测试（令牌断言、无焦点切 tab、搜索框聚焦不抢 tab）。
- macOS：`PRODUCT_NAME` → `Word Atlas`，补 `CFBundleDisplayName`，`minSize` 900×600；`project.pbxproj`/scheme 同步产品名，构建验证通过。
- `showWordDetail` 桌面改有界 `Dialog`（maxWidth 320–720、maxHeight 0.82 屏高）+ Esc/外部关闭，移动端保留底部抽屉；`WordDetailSheet.inset` 跳过 `DraggableScrollableSheet`。
- Learn：宽屏选项显示 1–4 键位角标、Esc 退出；`quiz.knownIt/correctAnswer/nextInterval/typeEnglish` 四条中英词条落地；关于页快捷键拆为学习/听书/练习三段。移动端系统导航栏颜色改为 `surfaceContainerHighest`，随 aurora/starlight 主题变化。

#### 22.4 iOS 模拟器替代验证
- 模拟器 `QA-iPhone17Pro-iOS272`（iPhone 17 Pro / iOS 27.2）Booted；`flutter build ios --debug --simulator --no-pub` + `simctl install/launch` 成功。
- 冒烟通过：冷启动与导览、五 tab、书房短文 732 篇、原版书入口（小王子 27 章）、词卡弹层、短文正文、练习、学习页；「我的」设置分区未逐项点击，记部分通过。
- macOS 锁屏且无可用的辅助功能/屏幕录制权限，改用临时 Flutter 驱动合成指针事件；临时 `qa_smoke_main.dart` 已删除，最终安装正式入口包。9 张截图在 `docs/qa/screenshots/`。
- §13 六场景（锁屏媒体卡、Control Center、后台切 App、来电/Siri/拔耳机、静音键、低电量）模拟器全部不可覆盖，均未标通过；报告 `docs/qa/ios-simulator-stress-2026-12-03.md`。

#### 22.5 Android 正常入口与 DEF-01/DEF-02 修复
- 构建：`flutter build apk --debug --no-pub`（默认入口，无 harness）；安装到干净 `qa_pixel_api35`（Android 15）与 MIUI 物理机 `192.168.0.26:37493`（Android 16）。正常 UI 路径：书房 → 原版书 → 小王子 → 第 1 章 → 播放。
- DEF-01 复现：两台设备均出现 `PLAYING` + position 冻结（37758 / 1989）+ 句子停在第 2 / 第 1 句、无新的 AudioTrack start。根因是 `reader_audio.dart` 在 `await _player.play()` 之后才置 `playing`；`just_audio` 的该 Future 到播放结束/暂停才完成，导致 `completed` 在 `loading` 状态被忽略，且暂停后旧 Future 继续发布 PLAYING（同时解释 DEF-02）。
- 修复：先置 `playing` 并 `publish`，再 `unawaited(_player.play().catchError(...))`；`_onPlayerState` 的 completed 分支恢复正常触发 `_advanceAfterGap()`。
- 修复后：模拟器 13:43–13:45 句子 17 → 31 → 46、position 5820→23220→32495 后章末 PAUSED；MIUI 真机 13:53–13:55 同样 17 → 31 → 46、position 5820→0→32480 后 PAUSED。缩短版通过。
- DEF-02：暂停后 3 分钟三次采样均 PAUSED、FGS 未回前台、wakelock 保持 REL；`keyevent 126` 恢复后 PLAYING(24200) 且 `isForeground=true types=0x2`，无 `ForegroundServiceStartNotAllowedException`/`DENIED`。
- 未执行：§8.1 完整 30 min 锁屏、§8.3 真人划卡、§8.4 拔耳机、§8.5 低电量 10 min；真人听感未判定。报告 `docs/qa/android-normal-entry-stress-2026-12-03.md`。

#### 22.6 阅读页英文不可见修复
- 真机截图确认：英文正文白色、与浅色背景重合；中文正常。
- 根因：`chapter_page.dart::_english()` 的 `RichText` 基础 `TextStyle` 未设 `color`，`RichText` 不继承 `DefaultTextStyle`，底层按白色渲染。
- 修复：英文基础样式取 `Theme.of(context).colorScheme.onSurface`，与中文一致；真机截图复验英文深色可读，高亮句/普通句均正常。

#### 22.7 全仓回归与构建
- `flutter analyze --no-pub` → No issues found!
- 14 个测试目录全绿，合计 **651 条**（批次 11 的 642 → 651：desktop 15→21、mobile 7→10，其余不变）。
- `flutter build macos --debug --no-pub` → `Word Atlas.app`；`flutter build ios --debug --simulator --no-pub` → `Runner.app`；`flutter build apk --debug --no-pub` → `app-debug.apk` 并安装两机。
- 遗留：§8.1/8.3/8.4/8.5 完整场景、§13 真机六场景、Web/字体/插画授权、桌面保存取消以外的文件选择原生端到端（iOS/Android 真机）仍待补。

## 23. 2026-12-03 批次 13 验证（例句查词 / 词形还原 / 浅色主题修复 / rc.3 附件复核）

提交区间 `d51f55a..81c162f`，5 个提交已推送 `origin/main`：`13d7a0e`（core 词形还原）、`407a370`（atlas 统一查词卡）、`82ed4cd`（reading 浅色主题）、`0733ef7`（gradlew mode）、`81c162f`（CHANGELOG）。

| 项 | 结果 | 说明 |
| --- | --- | --- |
| 例句点按查词统一 | ✅ | `wordFormCandidates` / `resolveWordId` 把 declined / studies / making 等屈折形式还原为词库原形；命中才可点，不规则形式不硬猜；core 9 条测试 |
| 统一查词卡 | ✅ | `showWordLookup`（居中弹层，外部/ESC 关闭）供例句单词与短文重点词共用；删除 `feature_reading` 重复实现；新增 `t.lookup.*` 4 条中英词条 |
| 浅色主题白字 | ✅ | `RichText` 不继承 `DefaultTextStyle`，正文基础样式补 `onSurface`；已学词按主题取 `gold` / `goldDeep` |
| 全仓静态检查 | ✅ | `flutter analyze --no-pub` → No issues found（134.7s） |
| 全仓回归 | ✅ | 14 个测试目录合计 **660** 条全绿：core 117、storage 83、me 57、today 80、galaxy 60、network 69、practice 48、ui_kit 40、reading 25、atlas 24、books 22、desktop 21、mobile 10、learn 4 |
| Release rc.3 复核 | ✅ | run `47021621193` 六个 job 全 success，Release（prerelease）附件齐全：`word-atlas-android-1.0.0-rc.3.apk` 59.8 MB、`word-atlas-macos-1.0.0-rc.3.zip` 20.0 MB、`word-atlas-windows-1.0.0-rc.3.zip` 12.9 MB、`SHA256SUMS.txt` |

#### 23.1 生成代码过期的真实阻断
- 一批改动完成后 `flutter analyze` 仍为 No issues，但 `apps/desktop` / `apps/mobile` 的测试**编译失败**：`switch` 枚举退化成 `dynamic`、`context` 未定义。根因不是源码，而是本地 `*.g.dart` / `*.freezed.dart` 过期（这些生成物不入库）。
- 按 CI 方式逐包 `dart run build_runner build` 重建后 660 条恢复全绿。melos 批量跑 build_runner 失败时不会点名失败包（本次把 galaxy 之外的包全 CANCEL），逐包执行更可靠。
- 结论：跨工作副本或改模型后必须先 `flutter pub get --offline` → `dart run slang` → 逐包 build_runner，再 analyze/test；analyze 通过不能替代编译验证。

#### 23.2 发布产物与工作区
- rc.3 产物对应批次 10 的代码，不包含批次 11–13；要出最新包需另打 `v1.0.0-rc.4`（约 25–30 分钟三平台构建）。
- `apps/mobile/android/gradlew` 索引模式在 `0733ef7` 对齐为 644，CI 的 Android job 显式 `chmod +x`；macOS 工作副本需保持磁盘文件同为 644，否则 `git status` 出现纯 mode 噪音。
- 遗留：rc.4 产物发布；Android §8 / iOS §13 完整真机压测；Web 平台配置；字体与插画授权。「只读保护下 `exportBackup()` 的导出语义」已在批次 14 解决，见本节「只读导出语义」行（docs/verification.md:1163）。

## 24. 2026-12-03 批次 14 验证（雅思专项 / 只读导出 / mobile→desktop 对齐 / CI 修复）

节点基线已复核：线上入口仍为 `index-DcKz1XwR.js`，chunk 哈希与 `docs/research/` 一致；参考仓库上游 HEAD 与 pinned submodule 同为 `c7bc4eef`。线上 `paraphrase.json`（约 1.8MB，400 关）与 `confusables.json`（约 274KB，226 组）可访问，但属于未授权私有数据，未入库；测试只用合成 fixture。Transfer 依赖私有后端与未授权载荷，本轮明确延后。

| 项 | 结果 | 说明 |
| --- | --- | --- |
| 雅思专项数据层 | ✅ | core 领域模型 + `paraphraseStars` / `judgeParaphraseAnswer` / `filterConfusableGroups` / `mergeDrillRecord` 等纯逻辑；network Retrofit API + 内存缓存远程源，受 `ContentPolicy.remoteCopyrightedEnabled` 门控；storage `SpecialtyDrillStore` 只写 `drills` |
| 专项 UI | ✅ | practice 页两个 comingSoon 改为可用 drill：关卡地图/4 题作答/星级与错题重练、组列表/搜索/状态与 CEFR 筛选/组详情/3 题小测；空态与数据源异常不崩 |
| 只读导出语义 | ✅ | `LocalProgressStore.canExportBackup` / `exportBackupSnapshot()`；只读时单库导出被拒绝且不给 picker 保存机会，分组全跳过不保存；内存/磁盘零改动 |
| i18n | ✅ | 新增 `t.practice.paraphrase*` / `confusable*` 与 `t.me.backupReadOnlyExport*`，zh/en 同步并跑 slang |
| 宿主 DI | ✅ | mobile/desktop 显式注册 `ParaphraseApi`、`ConfusablesApi`、`ParaphraseSource`、`ConfusableSource`、`SpecialtyDrillStore`；两端 DI smoke 与 drill 往返测试通过 |
| mobile→desktop 对齐 | ✅（有限） | 宿主层无遗漏业务能力；移动端平台特有能力（Android FGS、iOS 后台音频/抽屉）不迁移，避免破坏桌面 Shell/快捷键/有界弹层规范；只补批次 14 跨包注册 |
| 静态检查 | ✅ | `flutter analyze --no-pub` → No issues found（11.0s） |
| 全仓回归 | ✅ | 14 个测试目录合计 **712** 条全绿（660 → 712）：core 128、network 76、storage 92、me 64、today 80、galaxy 60、practice 64、ui_kit 40、reading 25、atlas 24、books 22、desktop 22、mobile 11、learn 4 |
| 本地构建 | ✅ | `flutter build macos --debug --no-pub` → `Word Atlas.app`；`flutter build apk --debug --no-pub` → `app-debug.apk` |

#### 24.1 rc.4 发布流水线修复
- 首个 rc.4 run `47059239039`：全仓验证、Windows 构建成功；macOS release 构建也成功（产物 `Word Atlas.app`），但打包步骤硬编码 `word_atlas_desktop.app` 并退出 1。根因是批次 12 把 macOS `PRODUCT_NAME` 改成 `Word Atlas` 后，CI 打包路径未同步。
- 修复 `.github/workflows/release.yml`：按 `Build/Products/$CONFIG/*.app` 自动发现产物，兼容两种命名；未产生 Release 附件，因此删除并重建 `v1.0.0-rc.4` 到修复提交 `561f460`，新 run `47064503619`。
- 结论：「macOS AOT 工具链问题」再次被证实为误判；失败发生在 build 后的 package 步骤。

#### 24.2 验收口径与遗留
- 专项数据接口仅在 `ContentPolicy` 授权时启用；release/AOT/Web 默认空数据，因此专项 UI 的空态是发布构建的预期表现，不是功能缺失。
- `Progress.version` 保持 2；专项记录沿用 `drills["para:<w>"]` / `drills["conf:<id>"]` 的 `{n,c,last}`，自动纳入备份与只读保护链。
- 遗留：Transfer 私有后端协议与授权；Android §8 / iOS §13 完整真机压测；Web 平台配置；字体与插画授权。

## 25. 2026-12-03 批次 15 验证（macOS 沙盒出站网络）

用户实机报错：macOS 端启动后任何远程请求都失败。

```
DioException [connection error]: The connection errored: Connection failed
Error: SocketException: Connection failed (OS Error: Operation not permitted, errno = 1),
address = 0xlei.tech, port = 443
```

`errno = 1`（EPERM）在 `connect()` 阶段返回，是 App Sandbox 拒绝出站连接的典型签名，不是 DNS、证书或 TLS 问题——TLS 失败会报 `handshake`/`CERTIFICATE_VERIFY_FAILED`，DNS 失败会报 `nodename nor servname`。

| 项 | 修复前 | 修复后 |
| --- | --- | --- |
| `DebugProfile.entitlements` | `app-sandbox`、`cs.allow-jit`、`network.server`、`files.user-selected.read-write` | 追加 `network.client` |
| `Release.entitlements` | `app-sandbox`、`files.user-selected.read-write`（无任何网络键） | 追加 `network.client` |

验证方式取「签名产物里的真实授权」，而不是读源文件：

```bash
codesign -d --entitlements :- "apps/desktop/build/macos/Build/Products/Debug/Word Atlas.app"
# app-sandbox / cs.allow-jit / get-task-allow / network.client / network.server / files.user-selected

codesign -d --entitlements :- "apps/desktop/build/macos/Build/Products/Release/Word Atlas.app"
# app-sandbox / get-task-allow / network.client / files.user-selected
```

`plutil -lint` 两个文件均 OK；`project.pbxproj` 无改动，未引入 Xcode 本地构建产出的 `ENABLE_*_NETWORK_CONNECTIONS` 噪音。

#### 25.1 诊断要点（避免重复误判）
- `network.server`（入站监听）与 `network.client`（出站连接）是两个独立授权，只有前者时沙盒允许本地起服务但禁止访问外网。
- Debug 与 Release 使用不同 entitlements 文件（`project.pbxproj` 的 `CODE_SIGN_ENTITLEMENTS` 映射），修一处不代表两处都好；本次 Release 是**连键都没有**，比 Debug 更严重。
- 该缺陷只在「真正带 App Sandbox 的包」上暴露：本机未开沙盒的临时运行、或 Xcode 本地构建临时注入的构建设置会掩盖它，因此必须以 CI/分发产物的签名授权为准。
- rc.4 三平台产物由提交 `561f460` 构建，早于本次修复，其 macOS zip 仍带该缺陷；需要重新出包才可作为可分发版本。

## 26. 2026-12-03 批次 16 验证（应用图标 / 中文显示名 / 界面语言切换 / 插画取图收敛）

本批四组改动，提交序列 `6119a34 → e66f990 → 544674e → 568d18d → c8d07bd → 08184c5 → 3b5470f → f29566f → 5ef36d8`（线性无分叉）。

### 26.1 验收基线

| 项 | 结果 |
| --- | --- |
| `flutter analyze --no-pub`（根级全仓） | `No issues found!` |
| 测试总量 | **815 条全绿**（desktop 31 / mobile 17 / core 133 / network 76 / storage 107 / ui_kit 73 / today 83 / me 66 / practice 73 / books 22 / reading 25 / galaxy 60 / learn 4 / atlas 45） |
| `flutter build macos --release` | `✓ Built .../Word Atlas.app (58.2MB)` |
| `flutter build apk --release` | `✓ Built app-release.apk (70.7MB)` |

### 26.2 图标与显示名

图标源文件入库于 `assets/branding/`：`app-icon.svg`（1024 主源）、`app-icon-rounded.svg`（824 内缩四角透明，macOS/Windows/Android legacy）、`app-icon-square.svg`（满幅无圆角，iOS 专用）、`app-icon-fg.svg`（108 viewBox，Android 自适应前景）。渲染走 `npm sharp` 出 2048 母版再 LANCZOS 降采样，**不对目标尺寸直接渲染**。

打包产物的实际键值（读的是构建产物，不是源文件）：

```
# plutil -p "build/macos/Build/Products/Release/Word Atlas.app/Contents/Info.plist"
"CFBundleName"        => "词光"
"CFBundleDisplayName" => "词光"
"CFBundleExecutable"  => "Word Atlas"
"CFBundleIdentifier"  => "com.skeyboy.wordAtlasDesktop"

# aapt2 dump badging app-release.apk
package: name='com.skeyboy.wordAtlasMobile'
application-label:    '词光'
application-label-en: 'Word Atlas'
application-icon-160: 'res/BW.xml'    ← 自适应图标（非 legacy PNG）
```

`Contents/Resources/AppIcon.icns` 由构建新生成，`sips` 导出目视确认是「星页」新图标。

#### 26.2.1 显示名的分层策略（为什么不是只改一个键）
- `PRODUCT_NAME`（`AppInfo.xcconfig`）= `Word Atlas` **刻意不动**：`.github/workflows/release.yml:207` 用 `find -maxdepth 1 -name '*.app'` 发现产物，发布资产名也是 ASCII，改它会把非 ASCII 带进路径与 zip 名。
- macOS 显示名要**两个键都改**才完整：Dock/Finder 取 `CFBundleDisplayName`，而菜单栏与 About 面板由 Cocoa 用 `CFBundleName` 填充。只改前者会留下「菜单栏仍是 Word Atlas」。
- iOS 显示名取 `CFBundleDisplayName`（原来是字面量 `Word Atlas Mobile`，且 `PRODUCT_NAME = $(TARGET_NAME) = Runner`，不是 `word_atlas_mobile`）；`CFBundleName` 保留原值降低风险。
- Android 走资源而非字面量：`res/values/strings.xml`（`app_name = 词光`）+ `res/values-en/strings.xml`（`Word Atlas`），manifest 改 `@string/app_name`。

#### 26.2.2 已知残留缺口（有依据接受，非疏漏）
- macOS 可执行文件名仍是 `Word Atlas`：活动监视器 / 强制退出 / `ps` 显示英文，是保住 `PRODUCT_NAME` 的必然代价。
- Windows exe 仍为 `word_atlas_desktop.exe`，`OriginalFilename`/`InternalName` 未改；标题栏与版本资源（`FileDescription`/`ProductName`）已是中文。
- 语言策略不对称：Android 英文系统显示 `Word Atlas`（`values-en`），iOS 恒为 `词光`（无 `InfoPlist.strings`）。
- **Android 启动器标签跟系统语言，不跟应用内 locale**：设置里切中英不会改变桌面图标下的名字，属系统行为。
- `res/values/strings.xml` **不可纳入 slang 生成流程**，否则会覆盖 `app_name`。当前 slang 只产出 Dart，无冲突。

### 26.3 界面语言切换

根因不是「设置页缺个下拉框」，而是三处都没接：
1. `AppSettings` 没有 locale 字段；
2. `MaterialApp.router` 既无 `locale`，也无 `localizationsDelegates`/`supportedLocales` —— Material 自带文案（返回按钮 tooltip、日期选择器）永远英文；
3. slang 4.19 的 `TranslationProvider` **不接受 `locale` 参数**（`super(settings: LocaleSettings.instance)`），只能靠 `LocaleSettings` 单例 + 其 locale 流驱动重建。

实现：`AppSettings.@Default('system') String locale`（旧备份缺键自动兜底）→ `packages/localization/lib/locale_scope.dart` 的 `AppLocaleScope` 卡在 `TranslationProvider` **之上**，同步完成前渲染 `SizedBox.shrink()` → 两端 `app.dart` 接 `locale`/`supportedLocales`/`GlobalMaterialLocalizations` / `GlobalWidgetsLocalizations` / `GlobalCupertinoLocalizations` 三件套。`supportedAppLocales` 与 `materialLocaleOf` 都由 `AppLocale.values` 派生，新增语种只改 `slang.yaml` 与 json。

#### 26.3.1 `setLocaleSync` 对 `en` 不可用（前提纠错）
slang 把 `en` 生成成 `deferred as l_en`，`AppLocale.buildSync()` 会抛 `_DeferredNotLoadedError`（调用链 `buildSync ← loadLocaleSync ← setLocaleSync`）。所以「同步设好、零空帧」不可行，只能异步 `setLocale`/`useDeviceLocale` + 门禁。代价是冷启动多一帧空白（首帧空、第二帧即目标语言），**不会出现先中文再跳英文**。移动端该帧在系统启动图之后，桌面端不可感知。

#### 26.3.2 行为变更（需产品确认）
默认值 `'system'` 意味着：原来无论设备语言一律中文，现在**英文系统用户首次启动即为英文**。若要老用户保持中文不变，把 `@Default('system')` 改成 `@Default('zh')`。

#### 26.3.3 测试可证伪性
`apps/desktop/test/locale_switch_test.dart` 断言三件事同时成立：`LocaleSettings.currentLocale`、`MaterialApp.locale`、以及中英文案的出现/消失。反向验证：把 `AppLocaleScope.build` 改成无条件返回 `child`（去掉门禁），「启动即为英文时不闪中文」立即红（`Found 1 widget with text "界面语言"`）。

> 坑：slang 的 `_GlobalKeyHandler` 在上一棵树 dispose 后仍持有 GlobalKey，若某条用例**中途失败**，挂起的 `updateState` 会在下一条报 `setState() called after dispose()`。排查语言相关测试失败时先看这个。

### 26.4 插画取图收敛为唯一入口

`packages/ui_kit/lib/src/state/illus_style.dart` 三个 provider：
- `illusStyleProvider` = `appSettingsProvider.select((s) => s.illus)`；
- `classicIllusIdsProvider` = classic 可用性清单（进程内一份缓存；私有词库为空集）；
- `illusImageUrlProvider`（`Provider.family<String, ({String id, bool thumb})>`）= **唯一解析入口**。私有词库直接透传 `source.imageUrl(...)` 不掺 classic；Remote 分支 classic 仅在 `illus == classic` 且 id 命中清单时生效，未就绪/失败/未命中一律回落 atlas（不能 404）。

八个调用点全部改经此入口：`atlas_word_tile`、`word_lookup_dialog`、`atlas_page` 的 morph 起点图（与词卡详情大图同 key 同源，过渡不闪图）、`ui_kit/word_tile`、`word_prefetch` 的两处实例化、`wotd_card`、`teaser_strip`、`learn_page` 两处、`WordIllusImage`。feature_atlas 里的旧同名 provider 已删除，避免两份缓存两次请求。

跨页面一致性的硬证据测试：同一 ProviderScope 预设 `illus=classic`，网格缩略图与词卡大图 thumb/full 的 URL **同时**断言为 `.../atlas/classic/...`；另有私有词库透传分支的独立断言。

#### 26.4.1 并行开发的间接教训
- 根级 `flutter analyze` 曾报 `CachedNetworkImageProvider isn't defined`，在 `packages/feature_today` 内单跑同一份代码却只剩 1 条 warning —— 是并发 `pub get` 污染了根 `package_config.json` 造成的**假阳性**。遇到「根上错、包内不错」，先重跑再判定。
- 插画统一这轮出现「agent 报完成但工作区还有 11 个文件未提交且编译不过」。判定收口不能听报告，要看 `git status --short` + 根级 analyze 的真实输出。

### 26.5 rc.5 发布产物复核（2026-12-03）

tag `v1.0.0-rc.5`（run `47093729145`）六个作业全 success：prepare / verify / Android / macOS / Windows / Release。Release 标记 `prerelease=true`（tag 含 `-` 自动判定）。

**以分发产物为验证对象**（不是本机构建）：

```
# 解压 word-atlas-macos-1.0.0-rc.5.zip 后
codesign -d --entitlements :- "Word Atlas.app"
# app-sandbox / files.user-selected.read-write / get-task-allow / network.client  ← rc.4 缺陷已修
plutil -p "Word Atlas.app/Contents/Info.plist"
# CFBundleName=词光 / CFBundleDisplayName=词光 / CFBundleExecutable="Word Atlas" / Identifier=com.skeyboy.wordAtlasDesktop

# aapt2 dump badging word-atlas-android-1.0.0-rc.5.apk
package: name='com.skeyboy.wordAtlasMobile' versionCode='6' versionName='1.0.0-rc.5'
application-label:'词光' / application-label-en:'Word Atlas' / application-icon-160:'res/BW.xml'
```

产物：`word-atlas-android-1.0.0-rc.5.apk`(70.7MB) / `word-atlas-macos-1.0.0-rc.5.zip`(23.4MB) / `word-atlas-windows-1.0.0-rc.5.zip`(15.1MB) / `SHA256SUMS.txt`。

#### 26.5.1 rc.5 仍是测试包，不可直接对外分发
两个签名层面的既有约束（非本批引入，但必须写明）：

| 平台 | 实际状态 | 后果 |
| --- | --- | --- |
| Android | `apksigner verify` 显示 `CN=Android Debug` | `release.yml:245` 在没有四个 `ANDROID_*` secret 时回落到 `signingConfigs.debug`（`build.gradle.kts:58-63`）。debug 签名不能上架、也不能与将来正式签名的包互相覆盖安装 |
| macOS | Release 签名带 `get-task-allow=true` | 未配置 Developer ID 证书，属开发签名。Gatekeeper 会给下载的 zip 打 quarantine，用户需右键 → 打开 或 `xattr -d com.apple.quarantine` |

要出可对外分发的包，需先配置仓库 secrets：`ANDROID_KEYSTORE_BASE64` / `ANDROID_STORE_PASSWORD` / `ANDROID_KEY_ALIAS` / `ANDROID_KEY_PASSWORD`，以及 macOS 的 Developer ID 证书与公证凭据。

## 27. 2026-12-04 批次 17 验证（移动端状态治理 / 路由深链 / 后台音频）

五个并行 Agent 按不重叠文件范围推进，主 Agent 统一重建生成代码、跑全仓回归并分批提交。先用只读审计定位有代码证据的缺陷，避免泛泛重构。

#### 27.1 后台音频回调绑定（feature_books）
- 根因：`BooksBackgroundAudio.bind()` 先 `unawaited(_ensureInit())` 再 `_handler?.attach(callbacks)`；首次调用时 `AudioService.init` 仍在 await，`_handler == null`，回调被静默丢弃。`reader_audio.dart` 的 `_backgroundBound` 一次性标记使其永不重绑 → 通知栏 play/pause/next/prev/seek 在整段引擎生命周期内全是 no-op。
- 修法：`_pendingCallbacks` 暂存，`_init()` 成功后统一 attach；`unbind()` 清空暂存，切断「迟到 init 回挂」。`publish()/idle()/emitIdle()` 未改。
- 测试 9 条：init 前/后 bind、重复 bind 覆盖、bind 后立即 unbind 不回挂、init 后 unbind 摘除、taskRemoved 抑制 pause 但 play 恢复、平台不支持与 init 失败均 no-op 不抛。

#### 27.2 学习会话时钟（feature_learn）
- 根因：`_elapsed = now - startedAt`，全仓无生命周期监听；锁屏 5 分钟回来答对时 `gradeFor()` 超过 slow 阈值（拼写 20s / 其他 9s）返回 `hard`，FSRS 间隔被压短，`DayStat.t` 顶满 90s。
- 修法：notifier 增 `resyncClock()`（仅进行中题目重置 `startedAt`，`ref.mounted` 保护）；`_elapsed` 加 90s 上限兜住漏事件与时钟回拨；`LearnPage` 改 `ConsumerStatefulWidget` 监听 `resumed`。
- 测试 6 条：5 分钟后答对判 `good`、幂等、未就绪不抛、上限生效、`resumed` 恰好一次、正常档位（3s 词义 good / 10s 拼写 good / 3s 拼写 easy）不变。

#### 27.3 练习计时与交互（feature_practice）
- 根因一：`submit()` 用 `now - currentStartMs` 冻结整段后台时间，WPM≈0 且随结算写进 `progress.typing`（500 条，重启仍在）。
- 根因二：两个 Timer 回调先 `ref.read` 后判 `mounted`，pop/切 tab 瞬间命中会抛 `UnmountedRefException` 或触发 autoDispose provider 重载词库。
- 根因三：窄屏专项用 `showModalBottomSheet` 未禁拖拽，下滑误关导致 `_run` 随 State 销毁、整轮作答丢失（PC 的 Dialog 无此路径）。
- 顺带修：`build()` 未初始化 `frozenCorrect/frozenTyped`，首次 `submit()` 按下标写入空列表会 `RangeError`（写测试时暴露）。
- 测试 13 条：后台 10 分钟后 WPM 正常且用时不含后台、幂等、上限截断、时钟回拨归零、Timer 顺序源码断言、resumed 触发校准、dispose 后走时不抛不重建、抽屉下滑/点遮罩不关闭。

#### 27.4 跨零点刷新与导入守卫（feature_today / feature_me）
- 今日页基准时间收敛到 `todayNowProvider`（普通 Provider，缓存到手动失效）；`_TodayPageState` 监听 `resumed`，用 `dayKeyOf` 比较日期键：跨天失效 `todayNowProvider` / `todayControllerProvider` / `examPlanDataProvider`，同天只 `setState` 更新问候语。下拉刷新同步失效时钟。
- 未盲加 `progressStreamProvider` 失效：其实现只 `yield store.progress`，不含日期依赖；真正按天缓存的是 `examPlanDataProvider`。
- `data_section.dart` 补 7 处 `await` 后缺 `context.mounted` 的分支（导入文件过大、reject、catch、两处导出 catch、reset 后两条），与既有 14 处对齐。
- 测试 5 + 2 条：跨天/同天 resume、dispose 后回调不碰 ref；选择器返回时页面已 dispose 不抛 `FlutterError`（oversize 与异常两条分支）。

#### 27.5 路由深链（feature_books / feature_reading / 两端宿主）
- 5 处 `Navigator.push(MaterialPageRoute)` 迁到 `pushPath`/`replacePath`：书房→书详情、章节页→聆听、章节页→下一章（`replacePath` 就地替换不堆积）、短文列表→文章页。
- `ArticleRoute` 补 `path: '/article/:id'`；新增 `ListeningRoute`（`/listen/:id/:chapter`）。`ListeningPage` 未标 `@RoutePage`，手写 `PageRouteInfo` 与生成代码不冲突。
- 过程中踩到 `Uri(pathSegments:)` 生成无前导 `/` 的相对路径导致桌面冒烟失败，改为首段空串生成绝对路径。
- 两端路由表与黄金表逐字一致；新增「文章深链从 path 回填 id」「文章页 push/pop 后 tab 索引与页面栈不重置」。`docs/routing.md` §2/§3.6/§6/§7 同步，已知问题降为已修。

#### 27.6 全仓回归
- 逐包重建生成代码（`feature_learn` / `feature_today` / `feature_practice` / `apps/desktop` / `apps/mobile`）后：`flutter analyze --no-pub` → No issues found（110.7s）。
- 14 个测试目录合计 **856 条**全绿（815 → 856）：core 133、storage 107、ui_kit 73、today 88、practice 86、network 76、me 68、galaxy 60、atlas 45、desktop 34、books 31、reading 25、mobile 20、learn 10。
- 未覆盖：真机物理返回键、真实切后台/锁屏、Android 通知栏实机点击均未验证（本轮以 widget 级 `handleAppLifecycleStateChanged` / `handlePopRoute()` 模拟）；页面始终保持前台跨零点仍需下拉刷新。

## 28. 2026-12-04 批次 18 验证（Windows exe 安装包 / macOS 双架构 dmg）

发布产物形态调整，属于产品要求而非重构：Windows 从「Release 目录 zip」改为真正的安装器，macOS 从「universal zip」改为 x64 / arm64 两个 dmg。

#### 28.1 Windows：Inno Setup 安装包
- 新增 `apps/desktop/windows/installer/word_atlas.iss`，三条要求直接写在脚本里：`[Languages]` 只有简体中文 + `ShowLanguageDialog=no`（默认中文）、不设 `DisableDirPage`（可改安装目录）、`[Tasks] desktopicon` 用 `Flags: checkedonce`（默认勾选桌面快捷方式）。
- `AppId` 固定 GUID，旧版覆盖安装走升级路径；`PrivilegesRequiredOverridesAllowed=dialog` 允许非管理员选「仅为我安装」，此时目录落到 `%LOCALAPPDATA%\Programs`。
- CI 新增 `Install Inno Setup` 步骤：扫 `Program Files` / `Program Files (x86)` 下的 `Inno Setup *` 目录，**按版本升序取 6 优先**（Inno Setup 6 商用免费；7 的编译器会打印 “Non-commercial use only”）；缺失则 `choco install`，中文语言文件缺失则 `choco upgrade` 后重试，仍缺失直接失败——不接受悄悄退化成英文向导。
- 版本号经 `env: WA_VERSION` 传入而不是内联表达式，脚本可独立解析与本地复现；`ArchitecturesAllowed/InstallIn64BitMode` 由弃用的 `x64` 改为 `x64compatible`。
- 附件名 `word-atlas-windows-<版本>-setup.exe`，`windows.meta` 的 `asset=` 指向该安装器。

#### 28.2 macOS：x64 / arm64 两个 dmg
- 同一 job 内 `for ARCH in x86_64 arm64`：`FLUTTER_XCODE_ARCHS` + `FLUTTER_XCODE_ONLY_ACTIVE_ARCH=NO` 透传给 xcodebuild。已核对 `flutter_tools/lib/src/macos/build_macos.dart`：release 分支 `archs == null`，工具自身不传 `ARCHS`，因此环境变量不会被覆盖（同时确认 `environmentVariablesAsXcodeBuildSettings()` 会剥 `FLUTTER_XCODE_` 前缀）。
- 每次换架构前 `rm -rf build/macos`，避免复用上次架构的 `.app` / derived data。
- 校验不靠标签：`PlistBuddy` 取 `CFBundleExecutable` → `lipo -archs` 读主二进制真实切片；缺少目标切片判失败，arm64 包含 `x86_64` 切片也判失败（否则就是把通用包冒充成单独 arm 包）。x64 若仍是通用二进制只告警（Intel 机器照常可跑）。
- dmg 用 `hdiutil create -format UDZO`，卷内放 app + `/Applications` 软链，拖入即安装。
- debug 兜底收窄：debug 的 `-destination` 被 Flutter 固定为宿主架构，交叉架构时再传 `ARCHS` 会冲突，因此只有「目标架构 == 宿主架构」才允许兜底，否则直接失败。
- `macos.meta` 写两行 `asset=`；`release_notes.py` 的 `load_meta()` 改为累积重复的 `asset` 键，构建与签名表里显示为 `a.dmg / b.dmg`。

#### 28.3 发布任务与自检
- 校验和改为 `sha256sum *.apk *.exe *.dmg`（`nullglob` + 空列表判错），Release 附件列表同步为 `dist/*.apk`、`dist/*.exe`、`dist/*.dmg`、`SHA256SUMS.txt`——去掉了不存在的 `*.zip`，否则 `fail_on_unmatched_files` 会直接失败。
- `ci.yml` 的 workflow 契约检查新增 `word_atlas.iss`、`hdiutil create`、`FLUTTER_XCODE_ARCHS`、`dist/*.exe`、`dist/*.dmg`，防止配置漂移。
- `scripts/test_release_notes.py`：fixture 改为 apk / exe / 两个 dmg + windows / macos / android 三份 meta，新增「Windows 行」「macOS 两个 dmg 同一行」断言，附件表断言覆盖 4 个文件。

#### 28.4 本轮真实验证
- `python scripts/test_release_notes.py -v` → **8/8 通过**（21.6s）。
- `yaml.safe_load(release.yml)` 通过；表达式分隔符各 27 处平衡；CI 契约必需项 0 缺失。
- 所有 `shell: bash` 步骤用 `bash -n` 逐个语法检查 → 0 失败；两个 `shell: pwsh` 步骤用 .NET `Parser::ParseFile` 解析 → 均 OK（本地 PS 5.1 需 UTF-8 BOM，CI 是 pwsh 7 默认 UTF-8）。
- **Windows 安装包做了真实编译**：用本机 Inno Setup 7.1.1 + `ChineseSimplified.isl`，对假产物目录（`word_atlas_desktop.exe` + `flutter_windows.dll` + `data/`）执行 `ISCC /DAppVersion=0.0.0-test /DSourceDir=... /DOutputDir=... /DLangFile=... word_atlas.iss` → 退出码 0，产出 `word-atlas-windows-0.0.0-test-setup.exe`（2.0 MB）；把 `x64` 改为 `x64compatible` 后重编无警告。
- 未覆盖：向导语言与快捷方式默认勾选未做 GUI 点击验证（编译期已是单一语言且 `[Languages]` 完整解析成功，逻辑上只能渲染中文）；macOS 双架构 dmg 需 macOS runner 才能真跑，本轮无 macOS 设备，未声称已产出 dmg。

#### 28.5 CI 首次验证失败与修正（2026-12-04）

- `v1.0.0-rc.6`（run `47254058564`）Windows job 在 `Install Inno Setup` 步骤失败：runner 上是 `C:\Program Files (x86)\Inno Setup 6\ISCC.exe`，`Languages` 目录没有 `ChineseSimplified.isl`；脚本走 `choco upgrade innosetup`，Chocolatey 报「InnoSetup v6.7.1 is the latest version available」，实际 upgraded 0/1，随后 throw。`v1.0.0-rc.7`（run `47256213479`）同一根因再次失败，macOS / Android / verify 均通过。
- 根因是**把「Inno Setup 6.5+ 自带中文语言文件」当成了事实**：6.x 官方发行包只有 29 种语言，简体中文属第三方翻译，7.x 才内置；而 Chocolatey 包停留在 6.7.1，upgrade 永远拿不到 7.x。
- 修正：`apps/desktop/windows/installer/ChineseSimplified.isl` 随仓库携带；`word_atlas.iss` 的 `LangFile` 默认值由 `compiler:Languages\ChineseSimplified.isl` 改为同目录文件；`Install Inno Setup` 步骤不再 `choco upgrade`，优先 `Test-Path` 仓库文件，其次才用 runner 自带文件，并用 `/DLangFile=` 传绝对路径。6.7.4 / 7.1.1 均实测可编译。
- 同轮 macOS 失败是另一独立问题：`echo "... $ARCHS（期望 ...）"` 中 `$VAR` 紧跟全角字符，bash 把多字节字符吞进变量名，`set -u` 下报 `ARCHS? : unbound variable`；已由 `ce72c04` 统一改为 `${VAR}` 并在 `ci.yml` 加契约守卫，rc.7 的 macOS job 已通过。
- 上述 Windows 修正当时只在工作树中、未纳入 rc.6/rc.7 的提交，故 CI 仍按旧脚本执行；须重新提交并打 rc.8 tag 才能验证。

## 29. 2026-12-04 更新功能 / 设置拆分 / PC 快捷键

#### 29.1 设置页拆分与路由
- `SettingsPage`（`@RoutePage()`）从 `MePage` 拆出，包含外观 / 学习 / 考试 / 数据四块；「我的」页只保留统计、热力图、预测、阅读活动与设置入口。
- 两端宿主在根路由栈新增 `Settings → /settings`（fullMatch，不进 MainShell children）；MePage 用 `context.router.push(const SettingsRoute())`，不使用 `pushPath`。
- `router_paths_test.dart` 补 `/settings` 深链与无 children 断言；`router_stability_test.dart` 黄金路由表补 `Settings: /settings`；AppRouter 仍由 `appRouterProvider` 唯一提供。

#### 29.2 应用内更新
- core 新增纯逻辑：semver 比较（忽略 build metadata）、平台资产选择、SHA256SUMS 解析与校验、每日日期键门禁；`core/test/update_test.dart` 14 条通过。
- network `GitHubUpdateSource` 走 `/releases` 而非 `/releases/latest`，支持 rc 预发布；digest 优先，缺失时拉 `SHA256SUMS.txt` 回填；`github_update_source_test.dart` 覆盖正式/预发布分流与校验值补齐。
- storage：`LocalUpdatePreferences` 写设备本地键（不进备份），`DioUpdateDownloader` 下载到临时目录、校验失败即删。
- 平台实现：Windows 静默 Inno Setup + 重启提示；macOS 打开 dmg 交 Gatekeeper；Android 特殊权限引导 + FileProvider 安装；iOS 仅打开发布页。
- 弹框正文限制最大高度并可滚动，按钮固定在操作区；用户可更新、稍后、忽略此版本。

#### 29.3 PC 快捷键
- 根因：`FocusableActionDetector` 只靠 `autofocus`，子 tab 的 auto_route FocusScope 同帧抢焦点；Windows 上 Alt+数字会被窗口菜单助记键吃掉。
- 修复：显式 `FocusNode` 首帧补 `requestFocus()`，平台化键位映射与展示文案抽成纯函数并单测；macOS `⌘1–5 / ⌘B`，Windows `Ctrl+1–5 / Ctrl+B`。
- `apps/desktop/test/shortcuts_platform_test.dart` 11 条覆盖映射与真实按键触发；既有 `app_shell_smoke_test.dart` 2 条 Ctrl 用例通过。

#### 29.4 本轮验证
- `flutter analyze --no-pub` → No issues found。
- 相关目录合计 377 条测试全绿；按 CI 14 目录逐包回归见本节末尾记录。
- 未覆盖：Windows/macOS 安装器真实 GUI 流程、Android `ACTION_MANAGE_UNKNOWN_APP_SOURCES` 真机跳转、iOS 商店审核，均需设备/账号人工验证。

#### 29.5 rc.8 打包复盘与 Android 修复
- rc.8 Release run `47280658827`：Windows exe（含中文 Inno Setup 向导）与 macOS 双架构 dmg 构建成功；Android APK 失败，Release job 被跳过。
- 根因：`permission_handler_android` 要求 Android SDK 37，CI 环境只有 36，`compileReleaseJavaWithJavac` 找不到 `android-37`。`47285610702` 是 CI（分析/测试）成功记录，不代表 APK 打包成功。
- 修复：去掉 `permission_handler` 依赖，安装未知应用权限的查询/跳转改走已有 `word_atlas/update` MethodChannel 的原生 `Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES`（API < 26 退回全局安全设置）；FileProvider 安装流程不变。
- 回归：`flutter analyze --no-pub apps/mobile` 无问题；移动端 23 条测试通过。Windows 本地复现 `android_file_picker` Kotlin 增量缓存文件锁问题（W: 盘环境，非本次代码引入），CI 需以 rc.9 Release run 结果为准。

## 30. 2026-12-08 移动端更新续装与 APK 后台下载（验证矩阵）

本批把 Android 更新从「下载完跳权限页即结束」改为「授权返回后自动续装」，并让 APK 下载能跨切后台 / 进程回收复用。本节只登记操作步骤与预期；实现由并行 agent 收尾，**未在本节标记任何真机通过**。

#### 30.1 安装权限开启后自动续装
- 操作：Android 真机先关闭本应用的「安装未知应用」权限 → 设置页检查更新 → 点「更新」下载完成 → 原生跳系统设置页 → 打开允许 → 返回应用。
- 预期：Dart 侧只收到一次 `needsPermission`（`apps/mobile/lib/src/update/mobile_update_installer.dart:44-53`）；`word_atlas_update` 记录的待装路径由 `MainActivity.onResume` 续装（`MainActivity.kt:74-110`）；系统安装器自动弹出，无需再次点更新；30 分钟 TTL 与文件缺失分支会清记录。
- 测试：`apps/mobile/test/mobile_update_installer_test.dart`（已落盘，覆盖 `started`→`needsRestart`、`needsPermission` 不重复跳设置页、`INSTALL_FAILED` 补开权限、`store`→`openedStore`、`MissingPluginException` 回退发布页、重复点击每次转发 `installApk` 六类分支）。命令：`cd apps/mobile && flutter test --no-pub test/mobile_update_installer_test.dart`。`onResume` 自动续装属原生真机路径，mock 测试不能替代。
- 状态：代码已落地、待真机复核。

#### 30.2 重复点击更新
- 操作：更新弹框出现后连续点「更新」；下载 / 安装失败后再次点「更新」。
- 预期：**不以吞掉第二次点击为契约**——每次点击都明确转发并给出 outcome；失败后 `busy` / `progress` 复位可再次 `install()`；原生先清 pending 再启动安装器，回前台不会因旧记录重复弹安装器。
- 测试：`apps/mobile/test/mobile_update_installer_test.dart`（重复点击每次都调 `installApk`）；`packages/feature_me/test/update_controller_state_test.dart`（今天已检测复位 `checking`、网络失败不写死日期可重试、下载失败复位 `busy`/`progress` 可再次安装、force 绕过已检测/忽略版本）。命令：`cd apps/mobile && flutter test --no-pub test/mobile_update_installer_test.dart`；`cd packages/feature_me && flutter test --no-pub test/update_controller_state_test.dart`。
- 状态：自动化用例已落盘；真机点击与回前台幂等等待人工验证。

#### 30.3 切后台下载继续
- 操作：点「更新」开始下载 → 立即切 Home / 锁屏 30 秒 → 回前台。
- 预期：下载任务不因 `initState`/`dispose` 被取消；回前台后进度与切走前连续（允许小幅前进，不允许回到 0 或重复下载完整包）；文件落到设备本地临时目录而不是备份/SharedPreferences。
- 测试：`apps/mobile/test/background_update_downloader_test.dart`（8 条：Map 参数入队 `start`、400/1000 进度上报、success 保留文件、failed 带原因且 `clear(deleteFile=true)`、sha256 成功/失败清理、missing 不误删、30min 超时短注入、通道缺失转异常）。命令：`cd apps/mobile && flutter test --no-pub test/background_update_downloader_test.dart`。真机辅助：`adb shell dumpsys activity processes | grep wordAtlas` 确认进程存活。
- 状态：自动化用例已落盘；切 Home / 锁屏的真实生命周期仍待人工验证。

#### 30.4 进程被杀后重进复用
- 操作：下载到一半时 `adb shell am force-stop com.skeyboy.wordAtlasMobile` → 重新启动应用 → 再次点更新。
- 预期：复用未完成临时文件并续传（或断点续传失败时明确提示重试），不无脑重新下载完整包；复用后仍做 sha256 校验；原生待装记录仍在 30 分钟 TTL 内时，`onResume` 不重复弹安装器。
- 测试：`apps/mobile/test/background_update_downloader_test.dart`（原生复用活动任务：进程被杀后再次点击不重下，复用已有任务；30min TTL 由短注入覆盖）。命令：`cd apps/mobile && flutter test --no-pub test/background_update_downloader_test.dart`。
- 状态：自动化用例已落盘；`adb shell am force-stop` 真机路径仍待人工验证。

#### 30.5 sha256 校验失败清理
- 操作：在下载器测试里注入被篡改的字节流（或在临时目录预置坏包）后调用 `UpdateController.install()`。
- 预期：校验失败即报错并停止安装；临时 APK 被删除，不留可误装文件；UI 显示下载/校验失败而非「已是最新版本」。
- 测试：`packages/core/test/update_test.dart`（`cd packages/core && flutter test --no-pub test/update_test.dart`）覆盖纯逻辑；`apps/mobile/test/background_update_downloader_test.dart`（`cd apps/mobile && flutter test --no-pub test/background_update_downloader_test.dart`）覆盖 sha256 成功 / 失败清理、failed 带原因 `clear(deleteFile=true)`、missing 不误删。
- 状态：自动化用例已落盘；真机临时目录残留待人工抽查。

#### 30.6 iOS 仅引导发布页
- 操作：iOS 模拟器或真机 → 设置页检查更新 → 弹框点「更新」。
- 预期：不下载 APK/dmg、不调用安装器；用 `LaunchMode.externalApplication` 打开发布页 `https://github.com/skeyboy/word-atlas-plus/releases`（`apps/mobile/lib/src/update/mobile_update_installer.dart:5,20-23,56-64`）；结果映射为 `openedStore`。
- 测试：`apps/mobile/test/mobile_update_installer_test.dart` 已覆盖 `store`→`openedStore` 且打开发布页、`MissingPluginException` 回退发布页；**iOS 平台专用用例待补**（当前无独立用例，iOS 分支行为直接是 `openStore()`→`openedStore`）。命令：`cd apps/mobile && flutter test --no-pub test/mobile_update_installer_test.dart`。
- 状态：通用发布页引导已自动化覆盖；iOS 专用用例与真机跳转待补。

#### 30.7 未完成 / 待验证项分类（交叉核对记忆与文档）
- **已完成**：更新检测改用独立 GitHub API Dio，`/releases?per_page=10` 保留 rc 分流（`.workbuddy/memory/2026-12-07.md:22-38`；`docs/release.md:122-134`）；rc 版本链路 tag→`--build-name`→semver 已确认，桌面自杀竞态随 rc.14 发布（`2026-12-07.md:34-48`）；rc.16 run `47962192157` 产出 5 资产、rc.17 记录例句交互调整（`2026-12-07.md:65-66`，rc.17 记忆未记 run 号，不虚构）；安装包为 Windows exe / macOS 双 dmg（`docs/release.md:31-40`；`docs/verification.md:28.1-28.4`）；进度键与 schema 门禁已接入（`docs/verification.md:1007,1045-1046`）；`ContentPolicy` 授权闸门已生效（`docs/verification.md:72,144,1161,1177`）。
- **已解决 / 文档陈旧**：`progress_guard` 接入（`docs/verification.md:986` 旧「尚未接入」已就地修正，批次 10 由 `local_progress_store.dart:146,166,208,272`、`me_controller.dart:241`、`settings/backup_version.dart` 完成）；只读导出语义（`docs/verification.md:1153` 旧「遗留」已就地修正，批次 14 见 `:1163`）。两者不再列为待办。
- **进行中**：安装权限续装（原生代码已落地，`CHANGELOG.md:65`、`docs/release.md:132`，待真机）；APK 后台下载 / 重复点击 / 复用 / 失败清理的自动化用例已落盘（`apps/mobile/test/background_update_downloader_test.dart`、`apps/mobile/test/mobile_update_installer_test.dart`、`packages/feature_me/test/update_controller_state_test.dart`），真机矩阵未执行；iOS 专用用例待补。
- **待人工验证**：§30.1–30.6 全部真机路径；iOS GUI 自动化与 Android §8 / iOS §13 完整压测（`docs/verification.md:1428`、`docs/development-roadmap.md:535`）。
- **已废弃 / 不再作为方案**：`/releases/latest`（跳过 prerelease，`.workbuddy/memory/MEMORY.md:43`）；`permission_handler` 查询安装权限（SDK 37 要求导致 rc.8 APK 失败，`docs/verification.md:1430-1434`）；`choco upgrade innosetup` 找中文语言文件（`docs/release.md:54-55`）；整句点击播放例句（rc.17 改为仅按钮发声，`.workbuddy/memory/2026-12-07.md:66`）。

