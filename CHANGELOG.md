# 更新日志

本文件按版本记录「新增了什么」与「修复了什么」。发布流水线会另外根据 Conventional Commits 自动生成 GitHub Release 说明（见 [docs/release.md](docs/release.md)）。

提交信息约定：

| 前缀 | 发布说明中的归类 |
| --- | --- |
| `feat:` / `feat(scope):` | 本版新增内容 |
| `fix:` / `fix(scope):` | 问题修复 |
| `chore:` / `docs:` / `refactor:` / `test:` / `ci:` / `perf:` | 其他变更 |

## 未发布（批次 7–17，基于 `f88721c..HEAD`）

### 本版新增内容

- **Reading 离线短文包**：新增 `ReadingAssetCache`（路径白名单、并发去重、失败静默）与 `ReadingOfflineManager`（批量预下载、进度回调、覆盖率统计）；`RemoteReadingSource` 在线失败时回退本地 JSON，Windows / macOS 桌面宿主与移动宿主 DI 均已接通。
- **阅读活跃度统计**：`core/study/reading_stats.dart` 纯函数统计已练习篇数、练习轮数、全对率、近 7 天活跃、连续活跃与活跃档位；「我的」页新增统计卡。
- **离线包 UI**：短文列表增加离线包入口、下载进度与失败提示，已缓存文章显示离线角标。
- **中英双语词条**：新增 `t.reading.offline*` 4 条与 `t.me.reading*` 14 条，slang 已重新生成。
- **仓库治理**：`reference/word-atlas` 登记为 git submodule（gitlink `160000`、固定 commit `c7bc4eef…`），`.gitignore` 不再整目录忽略 `reference/`。
- **发布流水线**：新增 GitHub Actions Release 工作流，打 `v*` tag 即构建并附加 Windows / macOS / Android 产物，自动生成含新增内容、问题修复与 SHA256 的发布说明。
- **Reading 容量治理**：`ReadingAssetCache` 新增 100 篇 / 16MiB 双上限、按访问时间 LRU 淘汰、整书离线包扩容与回落；`ReadingOfflineManager` 批量预下载前预留容量、清空后复位。
- **备份兼容性**：按参考仓库真实 v2 schema 导入 `app`/`version`/`progress.version`，导出补 `version`/`exported` 且会话置 null；新增 17 条回归测试。
- **CI 自检**：新增 `ci.yml`，在 push main / PR 时跑发布说明端到端测试与三份 workflow YAML 结构校验。
- **导入前备份预览**：`LocalProgressStore.inspectBackup` 只读识别备份种类、来源词库、词卡数与分组词库列表，不写盘不改内存。
- **跨词库导入确认**：导入跨词库单库备份时弹窗说明「来源词库 → 当前词库」的覆盖语义，可取消；`decideBackupImport` 纯函数解耦判定，11 条测试。
- **进度 schema 版本门禁**：core 新增 `progress_guard.dart`，提供版本状态判定、支持性检查与安全解析；未来版本标记为 `unsupportedNewer`，为后续「只读保护」铺路。
- **Release 预发布支持**：`v1.0.0-rc.1` 这类带后缀 tag 自动标记预发布，可用它完整验证三平台流水线而不误发正式版。
- **进度只读保护**：core 新增可选能力 `ProgressReadOnlyGuard`（原因 + 显式放弃），`LocalProgressStore` 在检测到「由更新版本写入」或「结构畸形」时进入只读，所有写路径短路。
- **只读状态可见**：设置页数据区顶部常驻横幅说明原因，并提供「以当前版本覆盖」二次确认；不会出现「新学的词没保存却毫无提示」。
- **更新版本备份提示**：导入由更高 schema 版本写出的备份时，提示「请先升级 App」而非笼统的格式错误；新增 `backupVersionStatus` / `backupSchemaVersion` 纯函数，controller 层同一道门禁（返回 `-3`）。
- **例句点按查词**：词卡例句里的纯文本单词可点，经 `wordFormCandidates` / `resolveWordId` 把 declined / studies / making 这类屈折形式还原成词库原形（命中才可点，不规则形式不硬猜）。
- **统一查词卡**：新增 `showWordLookup`（居中弹框，点外部或 ESC 关闭），短文重点词与例句单词共用同一张卡；`feature_reading` 里重复的查词实现已删除。
- **短文与聆听深链**：`ArticleRoute` 补 `/article/:id`、新增 `/listen/:id/:chapter`；书房→书详情、章节页→聆听/下一章、短文列表→文章页五处页面内跳转改走声明式路由，URL 与页面栈同源。
- **雅思专项 drill**：同义替换与易混词两个入口从占位变为可用关卡/组练习，含筛选、作答、星级/通过状态、错题重练与空态；进度沿用 `drills`，不改 `Progress.version`。
- **专项数据链**：core 新增词形/判定/星级/筛选纯逻辑，network 增加受内容授权门控的数据源，storage 提供统一 drill 读写；线上私有 JSON 未入库。
- **mobile 功能对齐 desktop**：逐项核对后确认宿主层无遗漏业务能力，补齐批次 14 新增 API / 数据源 / drill store 的 DI 注册；移动端平台特有能力不迁移。
- **Windows 改为 exe 安装包**：新增 `apps/desktop/windows/installer/word_atlas.iss`（Inno Setup），安装向导默认简体中文、保留「选择安装位置」允许改目录、默认勾选创建桌面快捷方式；`AppId` 固定 GUID，装过旧版走升级而不是并排装。
- **macOS 拆双架构 dmg**：同一 job 用 `FLUTTER_XCODE_ARCHS` 各构建一次，产出 `-x64.dmg` 与 `-arm64.dmg`（dmg 内含 `/Applications` 软链，拖入即装），并用 `lipo -archs` 校验主二进制真实切片，arm 包带 x64 切片即判失败。
- **移动端更新验证矩阵**：`docs/verification.md` §30 登记安装权限续装、重复点击、切后台 / 进程回收复用、sha256 失败清理与 iOS 发布页引导的操作与预期；自动化用例已落盘（`background_update_downloader_test.dart`、`mobile_update_installer_test.dart`、`update_controller_state_test.dart`），真机矩阵待执行。

### 问题修复

- **Android release 无法联网**：`apps/mobile/android/app/src/main/AndroidManifest.xml` 补齐 `android.permission.INTERNET`；此前仅 debug/profile 有该权限，正式包无法加载 Books / Reading / Atlas 静态 JSON 与封面。构建产物经 `aapt dump badging` 验证。
- **离线角标阻塞列表首屏**：`ReadingController.build()` 不再 await 磁盘缓存扫描；离线 id 改为进入页面后异步补齐。新增回归测试 `reading_offline_first_paint_test.dart`，避免共享盘/慢 IO 环境下短文列表停在 loading。
- **文档时态漂移**：submodule 完成后的 `.gitignore` 注释与 README / configuration / licensing 的不一致措辞已校准。
- **Reading 离线缓存无限增长**：此前 Reading 缓存没有篇数/字节上限，现在按 LRU 淘汰且保护刚下载文章；单篇超限时保留该篇、淘汰其它文章。
- **不支持版本的备份可能清空进度**：此前 `importBackup` 忽略 `app`/`version`，现在版本/app 不匹配一律拒绝且不改动内存与磁盘；空分组也按拒绝处理，不再重置导入计数。
- **发布说明漏掉首个无正文 commit**：`release_notes.py` 用 `str.strip()` 剥掉了 `\x1e`/`\x1f` 分隔符，导致区间内最早的无正文 commit 消失；改为 `rstrip('\n')` 并加回归测试。
- **跨词库导入重启后丢数据**：单库备份不含 `settings` 段时，`progress.datasetId` 变成来源词库而 `settings.dataset` 仍是当前词库，写盘键与启动读盘键不一致——导入的进度重启后消失，来源词库原有进度还被覆盖。现在单库导入一律并入当前词库并强制对齐 `datasetId`。
- **跨库导入静默覆盖**：此前备份里的 `settings.dataset` 会把用户当前词库悄悄换掉；现在只采纳除 `dataset` 外的设置字段，词库选择保持不变，并在导入前明确提示。
- **降级覆盖不可逆丢数据**：更高 schema 版本的进度在旧版本里被 `fromJson` 宽容解析后，任意一次保存都会把它降级成当前版本。现在判定为 `unsupportedNewer` 即只读，磁盘零改动，需用户显式选择覆盖。
- **发布流水线三平台构建失败**：三个 Build 步骤都在仓库根执行 `flutter build`，而应用位于 `apps/desktop` / `apps/mobile`，报 `Target file "lib/main.dart" not found`；macOS 因此被误判为 AOT 工具链问题并走 debug 兜底后仍失败。已改为在应用目录内构建。
- **真实词库回归在 CI 失败**：`atlas_flow_test.dart` 依赖 1.4G 的 `reference/word-atlas` submodule，CI 不拉取即 `StateError`；改为数据缺失时显式跳过并说明原因，本地初始化子模块后照常跑。
- **浅色主题正文只剩中文**：`RichText` 不继承 `DefaultTextStyle`，正文未显式给 `color` 时按白色渲染，浅色背景下英文几乎不可见。改为统一取 `colorScheme.onSurface`，已学词按主题分别用 `gold` / `goldDeep`。
- **只读保护下导出空进度**：磁盘进度由更新版本写入或结构畸形时，内存只是空占位，此前单库导出会生成一份误导性备份。现在拒绝保存并把原因提示用户；分组导出全部跳过时同样不产出空文件。
- **rc.4 macOS 打包失败**：批次 12 把 macOS `PRODUCT_NAME` 改为 `Word Atlas` 后，CI 打包仍硬编码 `word_atlas_desktop.app`。改为自动发现 `*.app` 产物，release 构建本身并未失败。
- **macOS 端启动即联网失败**：报 `SocketException: Connection failed (OS Error: Operation not permitted, errno = 1)`。根因是 App Sandbox 下缺 `com.apple.security.network.client`——`DebugProfile.entitlements` 只有 `network.server`（入站监听），`Release.entitlements` 完全无网络键，`connect()` 被沙盒直接拒绝并返回 EPERM。两个授权文件均已补 `network.client`，用 `codesign -d --entitlements` 读签名产物验证。
- **后台通知栏控制恒失效**：`BooksBackgroundAudio.bind()` 在音频服务初始化完成前把回调 attach 到 null handler，回调被静默丢弃；叠加引擎的一次性绑定标记后永不重绑，通知栏 play/pause/next/prev/seek 在整段播放周期内无效。改为暂存回调、初始化完成后补挂。
- **跨后台学习被判 hard**：`_elapsed` 用 `now - startedAt`，锁屏 5 分钟回来答对时耗时数十万毫秒，`gradeFor` 超过慢答阈值即返回 `hard`，FSRS 复习间隔被压短。现在回到前台重置进行中题目的起点，并给耗时加 90s 上限。
- **跨后台练习成绩污染历史**：练习计时把后台停留时间冻进 `elapsedMs`，WPM 接近 0 且随结算写入 `progress.typing`（保留 500 条，重启后仍在）。现在实时用时加上限、回到前台重置起点。
- **跨零点恢复后今日页数据陈旧**：日期在 provider build 内取一次并缓存，锁屏过夜后问候语是「早上好」但每日一词、今日计划、连续天数仍是昨天的，必须下拉刷新。现在按日期键判断跨天并失效相关 provider。
- **移动端专项抽屉误关丢整轮作答**：窄屏用 `showModalBottomSheet`，下滑手势会关掉抽屉并销毁整轮页内作答（PC 的 Dialog 无此路径）。现在禁用拖拽与遮罩关闭，保留关闭按钮与系统返回。
- **练习页 Timer 竞态**：两个定时回调先 `ref.read` 再判 `mounted`，pop/切 tab 瞬间会抛 `UnmountedRefException` 或触发 autoDispose provider 无谓重建。
- **Android 应用内更新授权后不续装**：`REQUEST_INSTALL_PACKAGES` 只能在系统设置页授予，此前 `install()` 跳完设置页就返回 `needsPermission` 收工，用户授权返回后不会安装 APK。现在原生把待装包路径写入 `word_atlas_update` 偏好，`onResume` 检测到已授权即续装（30 分钟 TTL、文件缺失自动失效、进程被回收后同样生效）；`installApk` 合并权限判断并回传 `started`/`needsPermission`/`store`，Dart 侧不再各自判断权限。
- **更新检测误报「已是最新版本」**：GitHub Releases 请求曾拼到词库域名返回 404；改用独立 `createGitHubApiDio()` 且保留 `/releases` 的 rc 分流，rc.12 端到端验证；桌面端安装自杀竞态随 rc.14 修复，不记为待办。

### 验证摘要

- `flutter analyze --no-pub`：No issues found。
- 14 个测试目录合计 **856** 条测试全绿（批次 16 为 815 条）：core 133、storage 107、ui_kit 73、today 88、practice 86、network 76、me 68、galaxy 60、atlas 45、desktop 34、books 31、reading 25、mobile 20、learn 10。
- 注意：本地 `apps/desktop` / `apps/mobile` 测试曾因生成代码过期出现「analyze 通过但编译失败」，按 CI 流程逐包 `dart run build_runner build` 后恢复；生成文件不入库，改模型后必须重建。
- `python3 scripts/test_release_notes.py -v`：8 条端到端测试全绿（含新增的 `.exe` / `.dmg` 附件表与 macOS 多产物 meta 累积断言）；三份 YAML 均通过 js-yaml 解析。
- Windows 安装包：本地用 Inno Setup 7.1.1 对 `word_atlas.iss` 做了真实编译冒烟（假产物目录 → `word-atlas-windows-0.0.0-test-setup.exe`，退出码 0，无警告），并把 `x64` 旧标识改为 `x64compatible` 消除弃用警告。
- macOS 双架构 dmg 需 macOS runner 才能真跑；本地仅做了 `bash -n` 语法检查与 `FLUTTER_XCODE_` 透传路径的源码核对（`flutter_tools/lib/src/macos/build_macos.dart` 在 release 时不传 `ARCHS`，故环境变量生效）。
- Android release APK：本地 NTFS 快照构建成功，59.7MB；`aapt dump badging` 确认 `INTERNET` 权限合并后仅 1 次。
- 真机交互压测与 iOS GUI 自动化仍待设备 / macOS 授权，不在 CI 覆盖范围。

## 历史版本

- `f88721c` 及以前：见 [docs/verification.md](docs/verification.md) 与 [docs/development-roadmap.md](docs/development-roadmap.md)。
