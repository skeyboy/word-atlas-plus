# 更新日志

本文件按版本记录「新增了什么」与「修复了什么」。发布流水线会另外根据 Conventional Commits 自动生成 GitHub Release 说明（见 [docs/release.md](docs/release.md)）。

提交信息约定：

| 前缀 | 发布说明中的归类 |
| --- | --- |
| `feat:` / `feat(scope):` | 本版新增内容 |
| `fix:` / `fix(scope):` | 问题修复 |
| `chore:` / `docs:` / `refactor:` / `test:` / `ci:` / `perf:` | 其他变更 |

## 未发布（批次 7–8，基于 `f88721c..HEAD`）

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

### 问题修复

- **Android release 无法联网**：`apps/mobile/android/app/src/main/AndroidManifest.xml` 补齐 `android.permission.INTERNET`；此前仅 debug/profile 有该权限，正式包无法加载 Books / Reading / Atlas 静态 JSON 与封面。构建产物经 `aapt dump badging` 验证。
- **离线角标阻塞列表首屏**：`ReadingController.build()` 不再 await 磁盘缓存扫描；离线 id 改为进入页面后异步补齐。新增回归测试 `reading_offline_first_paint_test.dart`，避免共享盘/慢 IO 环境下短文列表停在 loading。
- **文档时态漂移**：submodule 完成后的 `.gitignore` 注释与 README / configuration / licensing 的不一致措辞已校准。
- **Reading 离线缓存无限增长**：此前 Reading 缓存没有篇数/字节上限，现在按 LRU 淘汰且保护刚下载文章；单篇超限时保留该篇、淘汰其它文章。
- **不支持版本的备份可能清空进度**：此前 `importBackup` 忽略 `app`/`version`，现在版本/app 不匹配一律拒绝且不改动内存与磁盘；空分组也按拒绝处理，不再重置导入计数。
- **发布说明漏掉首个无正文 commit**：`release_notes.py` 用 `str.strip()` 剥掉了 `\x1e`/`\x1f` 分隔符，导致区间内最早的无正文 commit 消失；改为 `rstrip('\n')` 并加回归测试。

### 验证摘要

- `flutter analyze --no-pub`：No issues found。
- 14 个测试目录合计 **543** 条测试全绿（批次 7 为 510 条）：network 69、storage 52，其余目录保持不变。
- `python3 scripts/test_release_notes.py -v`：8 条端到端测试全绿；三份 YAML 均通过 js-yaml 解析。
- Android release APK：本地 NTFS 快照构建成功，59.7MB；`aapt dump badging` 确认 `INTERNET` 权限合并后仅 1 次。
- 真机交互压测与 iOS GUI 自动化仍待设备 / macOS 授权，不在 CI 覆盖范围。

## 历史版本

- `f88721c` 及以前：见 [docs/verification.md](docs/verification.md) 与 [docs/development-roadmap.md](docs/development-roadmap.md)。
