# 跨卸载进度恢复（影子快照）

## 目标与平台边界

在**用户根目录（home）**下维护一个隐藏目录，把「全部词库进度 + 应用设置」的分组快照自动镜像进去；app 被删除重装后，若本地数据为空则从快照恢复，无需用户手动导出/导入备份。

| 平台 | 持久根落点 | 卸载后是否保留 | 结论 |
| --- | --- | --- | --- |
| macOS | `$HOME/.word-atlas`（**已关闭 App Sandbox**） | ✅ 保留 | 真正跨卸载恢复 |
| Windows | `%USERPROFILE%/.word-atlas` | ✅ 保留 | 真正跨卸载恢复 |
| Linux 桌面 | `$HOME/.word-atlas` | ✅ 保留 | 真正跨卸载恢复 |
| iOS / Android | 应用沙盒内 Documents `/.word-atlas` | ❌ 系统清除 | **不承诺跨卸载**，仅作同版本内的数据损坏兜底 |

**为什么 macOS 关闭沙盒**：沙盒内 `getApplicationDocumentsDirectory()` 指向 `~/Library/Containers/<bundle-id>/Data/Documents`，卸载 app 会连容器一起删除，无法跨卸载；且沙盒禁止静默写 `$HOME`。当前为 GitHub Releases 的 dmg 分发（非 App Store），已在 `apps/desktop/macos/Runner/{DebugProfile,Release}.entitlements` 把 `com.apple.security.app-sandbox` 设为 `false`，从而可直接读写用户根目录。代价：失去沙盒防护、不能上架 App Store；若将来上架需改走 security-scoped bookmark + 文件选择器授权流程。

移动端因沙盒限制无法在卸载后保留任何应用内文件；要做到移动端跨卸载必须在 App 外部（系统文件选择器 / 云同步）另立方案，本实现不包含。桌面端用户也可自行定期复制该隐藏目录做二次备份。

## 目录与文件布局

```
<home 或移动端 Documents>/.word-atlas/   隐藏根（点开头）
├── progress-backup.json                 进度+设置分组快照（跨卸载恢复源）
├── progress-backup.json.tmp-<n>         原子写临时文件，成功后即消失
├── books-cache/                         书籍/短文缓存（原应用支持目录迁此）
└── offline/                             离线缓存 drift 库 offline.sqlite
```

- 目录名常量：`kPersistentDirectoryName = '.word-atlas'`（`packages/storage/lib/src/recovery_snapshot.dart`）。
- Unix 天然隐藏；Windows 上点开头按约定隐藏，读写与跨卸载保留不受影响。
- 缓存根也在此目录下：桌面端卸载后缓存保留，重装免重新下载；`books-cache/` 与 `offline/` 平级独立，仍不被 `CachedBooksSource.clearCache` 整删。
- 路径解析统一走 `persistentRootDirectory({baseDirectory, documentsDirectory})`：
  - `baseDirectory` 最高优先（测试注入）；
  - 桌面端取 home 环境变量（macOS/Linux `$HOME`、Windows `%USERPROFILE%`），**不调用 path_provider**，无插件环境也不挂起；
  - home 缺失回退 `getApplicationDocumentsDirectory()`；移动端直接用应用 Documents。

## 快照格式与语义

直接复用既有分组备份格式（`exportAllBackups()`），不引入新 schema：

```json
{
  "app": "word-atlas",
  "version": 2,
  "kind": "grouped",
  "progresses": { "<datasetId>": { ...Progress, "session": null } },
  "settings": { ...AppSettings },
  "skippedDatasetIds": [],
  "skippedReasons": {}
}
```

- 恢复入口 `importAndSave()`：与手动导入共用同一套 `app` / `version` / `progress.version` 门禁与零改动校验；非法/高版本快照被拒，内存与磁盘不改。
- 设置随快照恢复：导入后额外 `saveSettings()` 落盘，避免下次启动重复走恢复路径。

## 触发规则

**镜像（写快照）**——注入 `RecoverySnapshotStore` 后，以下路径成功落盘即刷新快照：

- `saveProgress()` / `saveSettings()` / `clear()` / `importAndSave()`（含分组直写多库）。
- 只读保护期间跳过：磁盘原文由更高版本写入或结构畸形时，导出会是空进度，不能拿它覆盖快照里可能完好的数据。
- 写走 `*.tmp-<n>` + rename 原子替换；**按目标路径串行化**（静态 `_writes` Future 链）+ 唯一临时名，避免连续 `saveProgress`/`saveSettings` 触发的并发镜像互相删除 tmp 导致最终文件丢失（真实踩坑，已加回归测试）。实现内部吞掉所有 IO 异常，存储受限时不影响进度主流程。
- **镜像必须非阻塞**（`unawaited(_mirrorSnapshot())`）：无插件 widget 测试环境里 path_provider 调用可能挂起，若在 `saveSettings`/`saveProgress` 路径 `await` 镜像，`router_stability_test` 的「设置变更 router 不变」用例会 `did not complete`（回归现场）。影子备份是旁路，绝不进入主流程的 await 链。

**恢复（读快照）**——仅在 `initialize()` 且 **全新安装** 时：

- 判定：磁盘既无 `word-atlas:settings` 键，也无任何 `word-atlas:v2:*` 进度键。
- 非全新安装（含用户主动清空进度、保留设置）不读快照，避免陈旧数据覆盖用户当前状态。
- 读取失败/文件缺失 → 静默跳过；快照非法 → 由 `importAndSave` 拒绝，零改动。

**默认构造 `LocalProgressStore()` 不启用任何快照 IO**，保持既有测试与行为不变；仅宿主 DI 注入真实 `DocumentsRecoverySnapshotStore`。

## 代码落点

| 关注点 | 文件 |
| --- | --- |
| 隐藏目录/快照端口与原子读写 | `packages/storage/lib/src/recovery_snapshot.dart` |
| 恢复触发、镜像编排、只读门禁 | `packages/storage/lib/src/local_progress_store.dart` |
| 缓存根统一到持久目录 | `packages/storage/lib/src/books_cache_host.dart`、`packages/storage/lib/src/offline/cache_database.dart` |
| 宿主注入 | `apps/{desktop,mobile}/lib/src/di.dart` |
| macOS 关闭沙盒 | `apps/desktop/macos/Runner/{DebugProfile,Release}.entitlements` |
| 端到端重装验证 | `scripts/verify_recovery.sh` + `scripts/verify_recovery_test.dart` |
| 契约测试 | `packages/storage/test/recovery_snapshot_test.dart`、`documents_recovery_snapshot_test.dart` |

## 验证

```bash
export PATH=/Users/lee/fvm/versions/3.47.8/bin:$PATH
flutter analyze                              # No issues found
flutter test packages/storage/test           # 122 passed
bash scripts/verify_recovery.sh              # 端到端重装恢复验证，All tests passed
```

`scripts/verify_recovery.sh` 是「重装能否自动恢复」的可执行验证：临时目录模拟用户根目录 → 真实 store 写入进度/设置 → 清空 SharedPreferences 模拟卸载 → 新建 store 重新 `initialize()` → 断言进度/设置恢复且落盘 → 再验证用户清空后快照不留旧数据。全程不依赖 path_provider 插件。

测试覆盖：无注入行为不变、进度/设置镜像、全新安装恢复全库+设置、已有数据不覆盖、用户清空后不错误恢复、非法/高版本零改动、IO 失败降级、隐藏目录与原子写、**并发写不丢文件**、两端 DI 装配。

## 人工验收清单（待执行）

- 桌面端：学习产生进度 → 退出 → 删除应用 → 重装 → 启动后卡片进度/书签/设置恢复；`~/.word-atlas/` 应在删除应用后仍存在。
- 桌面端：确认 `~/.word-atlas/books-cache` 与 `offline/` 在卸载后仍在，重装免下载。
- macOS：卸载前后核验 `~/.word-atlas/progress-backup.json` 保留；关闭沙盒后首次冷启动无权限弹窗、可正常读写。
- 移动端：确认卸载后 `<沙盒 Documents>/.word-atlas` 被清除，进度回到初始（符合文档声明；若要跨卸载需另立云方案）。
- 用户主动清空进度后重装：不应恢复出旧进度。
