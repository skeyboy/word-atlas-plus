# word-atlas-plus 长期笔记（精简版 2026-12-14）

## 定位与结构
「词光 Word Atlas Plus」= 开源词光（IELTS 7298 词/插画/英美发音/FSRS）的模块化 Flutter 重构。PC（macOS/Windows）与 mobile（iOS/Android）为独立宿主，业务在 packages 复用。
- `core` 领域模型(freezed)/FSRS-6/端口；`network` Retrofit+词库源；`storage` shared_preferences 进度+备份；`localization` slang；`ui_kit` 主题/布局/共享 locator；`feature_{today,atlas,learn,practice,galaxy,me,books,reading}` 业务；`apps/{mobile,desktop}` 宿主聚合路由与 DI。

## 环境
- fvm Flutter 3.47.8 / Dart 3.13.7，`.fvmrc`；macOS 路径 `/Users/lee/fvm/versions/3.47.8/bin/flutter`。
- build_runner 2.16.1 / freezed 4.0.1；`dart run slang` 单独跑，其余 `dart run build_runner build`。
- 跨 Windows/macOS 工作副本先 `flutter pub get --offline` 重建 package_config，否则 analyze 大量 URI 错；生成物 `*.g.dart`/`*.freezed.dart` 不入 Git，跨副本需重生成。CI 顺序：pub get → slang → 逐包 build_runner（melos 失败不点名）。
- 根级 analyze 偶发「包内正常」符号未定义多为并发 pub get 污染，先重跑。

## 高频不变量（踩坑记录）
- freezed 4：`abstract class with _$X`；Retrofit part 为 `.g.dart`，返回类型用非前缀 core 类型。
- 路由：跨包由宿主显式 PageRouteInfo；主 tab 子路由必须小写 `path`（`path:'atlas'`），否则深链/Redirect 失效；**AppRouter 只能用 `appRouterProvider` 的唯一实例**（每帧 `AppRouter()` 会重建 Navigator）；切 tab 用 `navigatePath`/`setActiveIndex`，禁用 `pushPath`。回归 `apps/*/test/router_{paths,stability}_test.dart`。
- 启动页（批次 22）：`StartupRoute` 独立根路由 `path:'/startup'` + `initial:true`；倒计时结束 `replaceAll([MainRoute()])` 出栈（返回不回启动页）。**MainShell 必须显式 `path:'/'`**（不再是 initial 时 auto_route 生成 `/MainShell`，tab 深链全挂）。**auto_route 的 `initial` 不参与正常冷启动**（location=`'/'` 直接 matcher 解析），靠两端 `router.config(deepLinkBuilder: startupDeepLinkBuilder)` 拦截首次根路径改道到 StartupRoute，具体路径深链跳过启动页直达。启动页组件在 ui_kit，`startupDurationProvider` 默认 Duration.zero（测试放行），main override 2 秒。widget test 里 replaceAll 后旧页有转场残留 ~6 帧，断言"启动页消失"用导航栈而非瞬时 finder。黄金表顶层路由含 Startup、MainShell path `'/'`。**进度/数字类动画必须在 AnimatedBuilder 的 builder 内部算值**——在 `build()` 里算好再被闭包捕获会导致整段冻结（真机曾出现倒计时恒为 2、进度环不动，`packages/ui_kit/test/startup_splash_test.dart` 是门禁）。**本地无 `android/key.properties` 时 release 用 debug 签名，与 CI 包签名冲突只能卸载重装**；mobile pubspec 无 version 字段，本地构建须显式传 `--build-number`（否则默认 code 1，覆盖不了旧包）。真机时序验证用 `screenrecord` + `ffmpeg fps=4,tile=5x4` 抽帧网格，单张 screencap 有 0.5s 级延迟易误判。
- 进度键 `word-atlas:v2:<datasetId>`；`progress.datasetId` 必须恒等于 `progressDatasetId(settings.dataset)`，否则导入的进度重启后消失并覆盖别的词库。备份导入一律并入当前词库（不隐式切换）；契约 `app='word-atlas'`、外层/进度 version=2，不支持版本拒绝且零改动；门禁唯一入口 `progress_guard.dart`（`load()` 与 `_backupKind` 接入仍是待办）；测试必须断言真实 SP 键。
- 只读导出：`canExportBackup`/`exportBackupSnapshot()`；只读单库导出拒绝。
- 内容授权：release/AOT 默认关闭远程正文，需 `--dart-define=CONTENT_LICENSE=granted`；线上 private JSON 只能经 ContentPolicy 门控，禁止入库。
- 主题：`accent` 是填充底、`accentText` 才是浅底强调文字，不可互借；`accentSoft`+`onAccentSoft` 成对；`theme_contrast_test.dart` 是门禁（正文 4.5:1 / UI 3:1）。
- 朗读：just_audio `play()` Future 在结束/暂停才完成，必须先置 playing/publish 再 unawaited(play())；`handleInterruptions:false` 避免自动恢复与句级状态失配。RichText 不继承 DefaultTextStyle，英文正文须显式 `color: onSurface`。
- 查词统一：`wordFormCandidates`/`resolveWordId`（core）+ `showWordLookup`（atlas）是例句/短文唯一入口。
- 离线缓存：进度/settings 留 shared_preferences，drift 只做可重建缓存；媒体「文件+表登记」不塞 BLOB；`offline/` 独立于 `books-cache/`；drift 锁 `>=2.31 <2.32` 无 codegen。
- 打包：显示名 `PRODUCT_NAME=Word Atlas`（CI `find -name '*.app'` 依赖），macOS 同时改 CFBundleDisplayName/CFBundleName；Android `app_name` 不可交 slang 输出；macOS 两个 entitlements（DebugProfile/Release）都要 `network.client`，验签产物用 `codesign -d --entitlements :-`；gradlew 索引 644（CI chmod +x）。
- 图标源唯一真相 `assets/branding/*.svg`，位图由 2048 母版降采样（本机用 npm sharp）。
- 多 agent 共享工作树禁止 `git add -A`，逐个点名 add。

## 里程碑（最新基线 815 测试，analyze 0 issue）
- P1–P6：Books 句级朗读/播放器/karaoke；Me 统计+热力图+考试计划；Today Journey/Streak/每日一词/话题磁贴/星光开场/学习偏好；Galaxy 手势+SessionGlow+海报；Atlas FLIP morph；词库 dataset 切换/校验；授权闸门。
- 批次 4–5：Practice judge/句集/typing/雅思入口；Reading CEFR 分页/字号/中英/查词/判断题/推荐算法。
- 批次 11–14：分组备份跳过版本异常键；备份保存 false=取消；file_picker 13.3.2 + share_plus 13.3.1（AGP9 可用组合）；专项进度 `para:`/`conf:` 走 `SpecialtyDrillStore`；跨包 DI 需宿主显式注册 ParaphraseApi/ConfusablesApi/数据源/SpecialtyDrillStore。
- 批次 15–16：macOS 沙盒双 entitlements；路由唯一实例；主题令牌；离线缓存方案；品牌资产统一；slang 4.19 `setLocaleSync` 对 en 抛 deferred 错，需异步 + `AppLocaleScope` 门禁；插画唯一入口 `illusImageUrlProvider`。
- QA：Android 真机 `docs/qa/android-audio-stress-2026-12-03.md`（DEF-01/02 待人工复核，勿无证据改代码）、iOS 模拟器压测报告同目录。rc.3（run 47021621193）只含批次 10 代码。
- 文档：`docs/verification.md`（§1–§26）、`docs/development-roadmap.md`（§1–§24）、`docs/offline-cache-plan.md`、`docs/licensing/`。

## 当前进行中（批次 18）
- 安装包形态改造：Windows Inno Setup exe 安装包、macOS 双架构（arm64+x86_64）dmg。
- **Windows CI 根因**：runner 预装 Inno Setup 6.7.x 不带 `ChineseSimplified.isl`（只有 7.x 内置），Chocolatey `innosetup` 最新只到 6.7.1，`choco upgrade` 空操作 → rc.6/rc.7 的 `Install Inno Setup` 步骤 throw。修法是仓库携带 `apps/desktop/windows/installer/ChineseSimplified.isl`，`.iss` 默认 `LangFile` 指向同目录，CI 传 `/DLangFile=` 绝对路径；**禁止再依赖 `compiler:Languages` 或 `choco upgrade` 找中文文件**（ci.yml 已加契约守卫）。
- rc.6 macOS 失败是另一问题：bash `$VAR` 紧跟全角字符被吞进变量名（`set -u` unbound），已由 ce72c04 改 `${VAR}`，rc.7 macOS 通过。
- 修正只在工作树，rc.6/rc.7 tag 不含；需提交后重新打 rc.8 tag 验证。

## 批次 19 关键不变量（2026-12-04）
- 设置从「我的」拆出为独立 `SettingsPage`，两端根路由 `/settings`（fullMatch，不进 MainShell children）；MePage 用 `context.router.push(const SettingsRoute())`，禁用 pushPath。生成路由黄金表需同步两端。
- 更新功能：core 纯逻辑（semver/资产选择/SHA256/日期门禁），GitHub Releases API 用 `/releases` 才能识别 rc；`/releases/latest` 会跳过 prerelease。资产 sha 优先 GitHub `digest`，缺失再拉 `SHA256SUMS.txt`。
- 更新本地状态写独立 SP 键 `word-atlas:update:last-check` / `...:skipped-version`，不进备份；「忽略此版本」只挡自动检测，手动 force 仍提示。
- 平台动作只在宿主：`UpdateInstaller` / `UpdatePlatform` 由 main 的 ProviderScope.overrides 注入。Windows 静默 Inno 安装后必须提示重启（[Run] 段 `skipifsilent` 不会自动拉起）；macOS 不自动挂载/复制 dmg，交 Gatekeeper；Android `REQUEST_INSTALL_PACKAGES` 是特殊权限，需 FileProvider content URI 安装；iOS 只能引导发布页/App Store。
- PC 快捷键：FAD 仅 `autofocus` 会被子 tab 的 auto_route FocusScope 同帧抢焦点，需显式 FocusNode 首帧 requestFocus；Windows Alt+数字会被系统菜单助记吃掉，改为 Ctrl+1–5 / Ctrl+B，macOS 用 ⌘1–5 / ⌘B。

## 批次 21 关键不变量（2026-12-08）
- mobile 更新 Channel `word_atlas/update` 的下载三方法参数必须传 Map：`startBackgroundDownload{url,fileName}`、`queryBackgroundDownload{id}`、`clearBackgroundDownload{id,deleteFile}`；`start` 的 path 只做有效性校验，安装必须用 `query` 返回的 path（COLUMN_LOCAL_URI 可能不同）。
- Android 后台下载走系统 `DownloadManager` 到 `getExternalFilesDir(DIRECTORY_DOWNLOADS)`；`file_paths.xml` 必须有 `external-files-path path="Download"`；同 URL 的 pending/running/successful 任务复用，failed 重入队；`POST_NOTIFICATIONS` 仅声明，拒绝不影响下载；sha256 校验在 Dart 侧，失败 `deleteFile=true`。
- 安装续装：`installApk` 返回 `started`/`needsPermission`/`store`；无权限时 pending 路径写 `word_atlas_update`（30min TTL，拒负 age），`onResume` 短重试后 `claimPending` 原子清空再启动安装器；每次调用先覆盖 pending，避免重复点击失效。
- 更新状态机：`check()` 提前 return 必须复位 `checking`；`markChecked` 只在 fetch 成功后写；`install()` 失败复位 `busy/progress` 以便重试。
- `progress_guard` 已接入 `load()`/只读保护/导出跳过（批次 10），文档旧「待办」表述已废弃；只读导出语义也已由 `canExportBackup`/`exportBackupSnapshot` 完成。
