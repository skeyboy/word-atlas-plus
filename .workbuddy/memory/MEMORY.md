# word-atlas-plus 项目长期笔记

## 项目定位
「词光 Word Atlas Plus」：基于开源词光（IELTS 7298 词、插画、英美发音、FSRS 间隔复习）的模块化跨平台 Flutter 重构。PC（macOS/Windows）与 mobile（iOS/Android）为两个独立宿主 app，业务 UI/逻辑全部在 package 中复用。

## 仓库结构
- `packages/core`：领域模型（freezed）、FSRS-6 调度器、端口抽象（纯 Dart）。
- `packages/network`：Retrofit 客户端 + 词库数据源（静态 JSON API）。
- `packages/storage`：shared_preferences 进度持久化 + 备份导入导出。
- `packages/localization`：slang 中英国际化。
- `packages/ui_kit`：主题 / 响应式布局 / 通用组件 / 共享 locator 与 Riverpod providers。
- `packages/feature_{today,atlas,learn,practice,galaxy,me}`：业务模块，均提供 @RoutePage 页面 + Riverpod controller；feature_me 可独立运行。
- `apps/mobile`、`apps/desktop`：两个宿主，各自聚合路由与 DI。

## 环境约定
- 使用 fvm Flutter 3.47.8（Dart 3.13.7），`.fvmrc` 已标记；调用 `/Users/lee/fvm/versions/3.47.8/bin/flutter`。
- 生成器版本锁定：build_runner 2.16.1 / freezed 4.0.1（analyzer 13.x 兼容）。
- slang 用 CLI：`dart run slang`；其余用 `dart run build_runner build`。

## 代码约定
- freezed 4 用 `abstract class with _$X`。
- Retrofit API 文件 part 名为 `.g.dart`；返回类型使用非前缀导入的 core 类型。
- 共享依赖容器 `appLocator`（ui_kit），宿主 `@InjectableInit()` 初始化。
- 跨包路由由宿主显式定义 PageRouteInfo 子类，不依赖 auto_route 跨包扫描。
- **主 tab 子路由必须显式小写 `path`**（`path: 'atlas'`，不能写成 `/atlas`）：auto_route 对未声明 path 的子路由用 PascalCase 的 route name 作路径，导致 `/atlas` 深链与 `RedirectRoute` 失效。回归测试 `apps/mobile/test/router_paths_test.dart`。
- 内容授权：`ContentPolicy`（core）在 release/AOT 默认关闭书房远程正文，发布需 `--dart-define=CONTENT_LICENSE=granted`；授权链见 `docs/licensing/`。

## 已落地能力（2026-12-01 P1）
- Books：句级朗读（just_audio，变速/英美/中英）、底部播放器+快捷键、全屏聆听 karaoke、章末雅思词表、进度恢复/已读。
- Me：5 项统计、20×7 热力图（`HeatmapGrid`）、考试计划反推（`exam_plan.dart`）、dailyNew 1–200。
- Today：Journey 三态卡、只复习/再学 5 个（`SessionIntent` 一次性槽）、时段问候、Streak 面板、每日一词。
- Galaxy：GAL-02 手势（`galaxy_gesture.dart` 纯逻辑 + 命中反变换）。
- 授权闸门：`packages/core/lib/src/licensing.dart`；文档 `docs/licensing/`。

## 已落地能力（2026-12-01 P4 追加）
- Atlas：网格词卡 FLIP morph（`word_morph_geometry.dart` + `WordDetailContent` 共用正文），无图/列表/星图/reduce-motion 回落弹层。
- Galaxy：会话结尾 `SessionGlowCard` 逐颗点亮今日新学词（`session_glow.dart` 纯逻辑；`AppSettings.starLit` + reduce-motion 双闸门）。
- Today：`word_prefetch.dart` 预取 due≤4+fresh≤6 词条分块（800ms 后）+ 今日页缩略图预热。
- 词库：`settings.dataset` 真实生效——core `dataset.dart`/`wordbook.dart`、storage 进度键 `word-atlas:v2:<datasetId>` 与 `switchDataset`、network `LocalAtlasSource`、Me 导入/即时切换（私有库空则拒绝）。备份仍只含当前词库。
- 验收基线：252 条测试（analyze 0 issue）；文档 `docs/verification.md` §6。

## 进度持久化与备份不变量（2026-12-03 起）
- 进度键固定为 `word-atlas:v2:<datasetId>`；**`progress.datasetId` 必须始终等于 `progressDatasetId(settings.dataset)`**。两者错位会导致 `saveProgress` 写到 A 键、启动 `load()` 读 B 键 —— 表现为「导入的进度重启后消失」并覆盖另一词库。`switchDataset` 与 `importBackup` 都必须在提交前对齐该字段。
- 单库备份导入语义：**一律并入当前词库**（`datasetId` 对齐、`settings.dataset` 保留用户当前选择），不再隐式切换词库；跨库时 UI 用 `LocalProgressStore.inspectBackup` + `decideBackupImport` 弹确认。
- 备份契约：`app='word-atlas'`、外层 `version=2`、`progress.version=2`；缺这些字段视为旧格式兼容读取；不支持版本一律拒绝且**拒绝时零改动**（内存 + 磁盘）。
- core `progress_guard.dart` 是版本门禁唯一入口（`ProgressVersionStatus` / `tryParseProgress`）；`load()` 与 `me_controller._backupKind` 尚未接入，属已知待办。
- 测试必须断言真实 `SharedPreferences` 键（`word-atlas:v2:word-atlas-open` / `-private`），不能只断言内存对象。

## 已落地能力（2026-12-01 P5 追加）
- Today：话题磁贴（`topic_tiles.dart` + Atlas `?topic=` 深链）、`TeaserStrip` 今日新词缩略图、`TodayState.recentMistakes` 已删。
- ui_kit：`StarlightSplashGate` 星光开场（`AppSettings.splashDate` 每日一次；`splashStarPositions` 确定性布局），Today 点星按计划词序开词卡。
- 词库：`validateWordbook`/`wordbookTemplate` 校验报告与模板；`exportAllBackups` 分组备份（单库/分组双格式导入兼容）。
- 验收基线：298 条测试；文档 `docs/verification.md` §7。

## 已落地能力（2026-12-01 P6 追加）
- Today：星光开场 hover/点击气泡显示词形（`starLabel`，Today 循环补齐 starLabels）；学习偏好弹层（`learning_prefs.dart` 起点/路线/话题，`applyLearningPrefs` 归一化，入口路线卡 tune）。
- Galaxy：星座海报按 `settings.wordFont` 渲染词形（`posterWordStyle`）。
- Books：修复 Android 前台服务历史缺陷（audio_service 0.18.19 manifest 为空，宿主需自备权限/服务声明 + `AudioServiceActivity`）；`shouldReleaseForeground` + idle/onTaskRemoved 加固；压测方案 verification §8。
- 验收基线：333 条测试；文档 verification §8/§9。

## 已落地能力（2026-12-02 批次 4 追加）
- 环境：跨 Windows/macOS 工作副本后先 `flutter pub get --offline` 重建 `.dart_tool/package_config.json`，否则 analyze 报大量 URI 解析错。
- Practice：P2 judge 接 UI（逐词着色 + 六档 t.practice.judge.* 反馈）、P3 daily/ielts/mix 句集 + blind/slow 偏好 + 音频三档提示、typing 500 条；P4 雅思入口占位。
- Books：离线包清理/容量回落链（storage restoreDefaultCapacity + network deleteOfflinePack + 两端 DI releaseOfflineCapacity）；`AudioPlayer(handleInterruptions:false)` 中断单一源，避免 just_audio 自动恢复与句级状态失配。
- i18n：practice 89 处 + books 13 处内联文案回填，共 +84 key；占位符约定 `.replaceAll('{x}')`，勿用 slang 参数形式。
- 验收基线：446 条测试；文档 verification §14、roadmap §12；iOS §13 / Android §8 真机压测待执行。

## 已落地能力（2026-12-02 批次 5 追加）
- Reading R4–R9：`reading_page.dart` CEFR 筛选 + 12 篇分页 + 已学/已练标记；`article_page.dart` 五档字号与中英对照持久化（`AppSettings.readingFontIndex/readingBilingual`）、token 实线/虚线样式、重点词 chips、下一篇推荐。
- 查词：`reading_lookup_sheet.dart` 移动抽屉/桌面有界弹层，复用 feature_atlas `wordEntryProvider`/`showWordDetail` 与 ui_kit `AudioBar`；ESC/外部关闭，语义标签用词形。
- 判断题：`reading_quiz_view.dart` + `reading_quiz_logic.dart` 单选锁定、三态选项、三档结果、重练轮次；只写 `drills["read:<id>"]`，不碰 cards/days/mistakes。
- 纯逻辑：`reading_recommend.dart`（排序/推荐/筛选/分页/有效题），配套 19 条新增单测；新增 `t.reading.*` 中英词条，占位符仍用 `.replaceAll('{x}')`。
- 验收基线：465 条测试；文档 verification §15、roadmap §13；生成物 `*.g.dart`/`*.freezed.dart` 不入 Git，跨工作副本需重新生成。

## 批次 11（2026-12-03，macOS PC 环境）
- 分组备份 `exportAllBackups` 按 `progressVersionStatus` 过滤：v3/畸形键跳过并写入 `skippedDatasetIds`/`skippedReasons`，访问器可查；UI 全跳过时不保存、部分跳过提示数量。导入端忽略未知顶层字段，兼容旧备份。
- feature_me 引入 `flutter_test`。`MeActions` 为 autoDispose 且全仓仅 `ref.read(notifier)`，异步写操作需 `ref.keepAlive()`；只读原因提升为 provider state 后 DataSection 用 `ref.watch`。
- 根 `.gitattributes`：文本 LF、bat/cmd CRLF、二进制 binary；`gradlew` 必须保留 `100755`。跨平台切换先 pub get 再生成。
- Android 真机压测报告 `docs/qa/android-audio-stress-2026-12-03.md`：前台服务接线基本正确；DEF-01（PLAYING 但无解码、句子停滞）与 DEF-02（暂停静置后 FGS 被 Android 16 拒绝重启）待人工复核，勿无证据改代码。
- 验收基线：642 条测试；文档 verification §21、roadmap §19。Release `v1.0.0-rc.3` 三平台产物全绿。

## 批次 12 关键不变量（2026-12-03）
- Books 正常入口：`feature_books` 的 `BooksView` 是无 Scaffold 的书架内容，`BooksPage` 只是薄壳；书房第二 sub-tab 内嵌 `BooksView`，独立深链 `/books`、`/books/:id`、`/books/:id/chapter/:chapter`，`/read?tab=books` 走 `DefaultTabController.initialIndex`。
- 备份保存契约：`BackupFilePicker.saveJson` 返回 `Future<bool>`，false=用户取消，UI 不得提示「已保存」；桌面 file_picker 13 的 `pickFiles` 返回 `List<PlatformFile>`、`saveFile` 返回 `Uri?`。
- 依赖：file_picker 13.3.2 + share_plus 13.3.1（win32 ^6）是 AGP 9 + `builtInKotlin=false` 的可用组合；file_picker 11 的 Android 插件不会编译 Kotlin。升级后若 Gradle 报插件类未解析，先 `flutter clean` 再 build。
- 朗读引擎：just_audio 的 `play()` Future 在播放结束/暂停才完成；**必须先置 playing/publish，再 unawaited(play())**，否则 completed 在 loading 被忽略（DEF-01），暂停后旧 Future 还会重新 publish PLAYING（DEF-02）。
- RichText 不继承 DefaultTextStyle：正文英文必须显式 `color: colorScheme.onSurface`，否则浅色主题按白色渲染，表现为「只能看到中文」。
- 批次 12 验收基线：651 条测试；文档 verification §22、roadmap §20；QA `android-normal-entry-stress-2026-12-03.md`、`ios-simulator-stress-2026-12-03.md`。

## 批次 13 不变量（2026-12-03）
- 例句查词统一：`wordFormCandidates`/`resolveWordId`（core）只把可还原的屈折形式映射到词库原形；`showWordLookup`（atlas）为例句/短文共用的唯一查词弹层，reading 侧不得再保留重复实现。
- **analyze 通过不等于测试可编译**：本地 `*.g.dart`/`*.freezed.dart` 过期会让 desktop/mobile 测试编译失败（switch 枚举退化 dynamic、context 未定义）。改模型或跨工作副本后按 CI 顺序重建：`flutter pub get --offline` → `dart run slang` → 逐包 `dart run build_runner build`；melos 批量失败不点名失败包，逐包跑更可靠。
- gradlew 索引模式固定 644（CI Android job 显式 `chmod +x`）；macOS 工作副本磁盘文件也保持 644，否则 `git status` 持续出现纯 mode 噪音。
- rc.3（run `47021621193`）产物对应批次 10 代码，不含批次 11–13；最新包需 `v1.0.0-rc.4`。
- 批次 13 验收基线：660 条测试（core 117/storage 83/me 57/today 80/galaxy 60/network 69/practice 48/ui_kit 40/reading 25/atlas 24/books 22/desktop 21/mobile 10/learn 4）；文档 verification §23、development-roadmap §21。

## 批次 14 不变量（2026-12-03）
- 线上 private JSON（paraphrase/confusables）只能经 ContentPolicy 门控访问；release/AOT/Web 默认空数据是预期。禁止把抓取的线上数据写入仓库；测试只用合成 fixture。Transfer 需私有后端 + 授权，暂缓。
- 专项进度沿用 `Progress.drills`：同义替换 `para:<w>`、易混词 `conf:<id>`，记录 `{n,c,last}`；`Progress.version` 保持 2，不新增字段。新增 `SpecialtyDrillStore` 统一写回。
- 只读导出：`LocalProgressStore.canExportBackup` / `exportBackupSnapshot()`；只读时单库导出必须拒绝，分组导出全跳过不保存，避免空备份覆盖真数据。
- macOS CI 打包：自批次 12 起 `PRODUCT_NAME=Word Atlas`，产物为 `Word Atlas.app`；release.yml 按 `*.app` 自动发现，不再硬编码 `word_atlas_desktop.app`。本地 `flutter build macos` 会带出 pbxproj 设置噪音，提交前还原。
- 宿主跨包 DI：network/storage 的 @LazySingleton 不会被宿主 @InjectableInit 扫描；mobile/desktop 必须显式注册 ParaphraseApi / ConfusablesApi / ParaphraseSource / ConfusableSource / SpecialtyDrillStore。
- 批次 14 验收基线：712 条测试（core 128、network 76、storage 92、me 64、practice 64、desktop 22、mobile 11，其余不变）；文档 verification §24、development-roadmap §22。

## 批次 15 关键不变量（2026-12-03）
- **macOS 沙盒**：`DebugProfile.entitlements` 与 `Release.entitlements` 都必须有 `com.apple.security.network.client`（出站）；`network.server` 只管入站。两者是不同文件（`CODE_SIGN_ENTITLEMENTS` 分映射），修一处不等于两处都好。验证取签名产物：`codesign -d --entitlements :- "<X>.app"`，不要读源文件。
- **路由实例唯一**：`app.dart` 必须用 `appRouterProvider` 提供的唯一 `AppRouter`，**禁止在 build 里 `AppRouter()`**。auto_route 的 `delegate()` 按实例缓存（`_lazyRootDelegate ??=`），每帧新实例 → 新空 delegate → Navigator 重建回 initial route，表现为「设置切换导致整个应用重新加载」。回归见 `apps/*/test/router_stability_test.dart`（含两端共享路由黄金表）。
- **tab 跳转**：禁止用 `router.pushPath` 切 tab（会压第二个 `MainShell`，`pageCount` 1→2）；用 `navigatePath` 或 `AutoTabsRouter.setActiveIndex`。
- **主题令牌**：`accent`（填充底）与 `accentText`（浅底上的强调文字）是两套令牌，不可互借——金色 `#E8B44A` 在纸白上仅 1.77:1。`accentSoft` 必须与 `onAccentSoft` 成对；深色主题的 `accentSoft` 取深色调。`packages/ui_kit/test/theme_contrast_test.dart` 是对比度门禁（正文 4.5:1 / UI 3:1），改配色必须过它。
- **离线缓存**（`docs/offline-cache-plan.md`）：进度与 settings **继续留 `shared_preferences`**（`ProgressStore.progress` 是同步 getter），drift 只承载可重建缓存；媒体走「文件 + 表登记」不塞 BLOB；缓存根 `offline/` 必须独立于 `books-cache/`（后者 `clearCache` 会整删根）。drift 锁 `>=2.31.0 <2.32.0` 且**无 codegen**（2.32+ 依赖 sqlite3 3.x hooks）。平台构建仍需联网（Windows CMake FetchContent）。
- **提交纪律**：多 agent 共享同一工作树时，**禁止 `git add -A`**，逐个点名 add；否则会把别人未提交的改动卷进自己的提交（`ec788c8` 混入 5 个 ui_kit 文件）。

## 批次 16 关键不变量（2026-12-03）
- 图标源唯一真相在 `assets/branding/*.svg`（4 份：满幅 / 824 内缩 / iOS 满幅方 / Android 108 前景）；位图由 2048 母版降采样，禁止对小尺寸直接渲染。本机无 rsvg/inkscape/magick，渲染走 `npm sharp`。
- 显示名：`PRODUCT_NAME` 永远保持 `Word Atlas`（CI `find -name '*.app'` + ASCII 资产名依赖）；macOS 必须同时改 `CFBundleDisplayName`（Dock/Finder）与 `CFBundleName`（菜单栏/About）；Android 走 `app_name` 资源，**该文件不可交给 slang 输出**。
- 语言切换：slang 4.19 `TranslationProvider` 无 `locale` 参数；`setLocaleSync` 对 `en` 抛 `_DeferredNotLoadedError`（`deferred as l_en`），只能异步 + `AppLocaleScope` 门禁（在 `TranslationProvider` 之上，完成前 `SizedBox.shrink()`）。`AppSettings.locale` 默认 `'system'`。
- 插画取图唯一入口 `illusImageUrlProvider`（family key `(id, thumb)`）；私有词库透传 `source.imageUrl` 不掺 classic，Remote 未就绪/未命中回落 atlas。新增插画面必须走此入口，不要各写一遍判断。
- 验收基线：815 条测试（analyze 0 issue）；`docs/verification.md` §26、roadmap §24。
- 协作口径：根级 analyze 报「包内正常」的符号未定义多为并发 `pub get` 污染 `package_config.json` 的假阳性，先重跑；agent 报完成须以 `git status --short` + 根级 analyze 复核。
