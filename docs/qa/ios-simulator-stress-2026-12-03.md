# iOS 模拟器验证报告（2026-12-03）

- 范围：按用户要求「iOS 采用模拟器代替」，在 iOS 模拟器上做 App 可安装 / 可启动 / UI 冒烟，并对 `docs/verification.md` §13 六场景做**模拟器可覆盖性判定**。
- 执行人：dev-ios-sim（团队后台执行）。
- 执行时间：2026-12-03 12:26 – 12:58 CST；报告生成 12:59 CST。
- **重要边界**：本报告全部结论仅适用于 **iOS 模拟器 + Debug 构建**。§13 六场景**没有任何一项被标记为通过**，也不能替代真机 Release/Profile 验证；`docs/qa/ios-audio-stress-2026-12-02.md` 中的真机结论仍然有效（该次真机被锁屏阻断，六场景同样未执行）。
- 未修改任何产品业务代码；临时驱动入口已删除；未 git commit。

## 1. 设备与环境

| 项 | 值 |
| --- | --- |
| 模拟器 | `QA-iPhone17Pro-iOS272`，UDID `6A29CC5B-6AF5-4165-A9F8-8064818E6751` |
| deviceType / runtime | `com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro` / `com.apple.CoreSimulator.SimRuntime.iOS-27-2`（iOS 27.2，24B91016s） |
| 逻辑分辨率 | 402 × 874 pt（驱动截图尺寸）；`simctl` 截图 492 × 1064 px |
| Flutter | 3.47.8 stable（`/Users/lee/fvm/versions/3.47.8/bin/flutter`，Dart 3.13.7） |
| 构建类型 | **Debug + `--simulator`**（Profile 不支持模拟器；Release 需真机签名） |
| bundle id | `com.example.wordAtlasMobile` |
| 产物 | `apps/mobile/build/ios/iphonesimulator/Runner.app` |
| Xcode | 27.2，`xcode-select -p` = `/Applications/Xcode.app/Contents/Developer` |
| UI 自动化条件 | macOS 桌面处于锁屏；`computer-use` 缺「辅助功能 / 屏幕录制」权限；`osascript System Events` 报 `-10004` 权限违例。因此**没有人工/系统级 GUI 点击**，改用临时 Flutter 驱动入口合成指针事件完成点击冒烟 |
| 模拟器收尾 | **保留 Booted 状态**，已安装并启动**正式入口** `lib/main.dart` 的 product 包（非驱动包），便于人工接手检查 |

## 2. 命令与过程

### 2.1 构建与安装

```bash
xcrun simctl boot 6A29CC5B-6AF5-4165-A9F8-8064818E6751
cd apps/mobile
/Users/lee/fvm/versions/3.47.8/bin/flutter build ios --debug --simulator --no-pub
xcrun simctl install <udid> build/ios/iphonesimulator/Runner.app
xcrun simctl launch <udid> com.example.wordAtlasMobile
xcrun simctl io <udid> screenshot --type=png <path>
```

注意：直接执行 `flutter build ios --debug --no-pub`（不带 `--simulator`）会构建 **iphoneos 真机包**，无法安装到模拟器；必须使用 `--simulator`。

### 2.2 构建阻塞与处理（并发协作导致，非本任务引入）

1. 12:26 首次构建失败：`strings.g.dart` 未包含队友新增的 `quiz.practiceNoProgress / nextSoon / revealAnswer`、`me.aboutShortcutsLearn / Listen / Practice` 键（zh/en.json 已有）。已通知 dev-shared-ui，并在 `packages/localization` 执行 `dart run slang` 重新生成（生成物为 gitignore 文件，未改 json 源文件）。
2. 随后 `flutter pub get` version solving failed：dev-backup-picker 新增的 `file_picker: 13.3.2` 经 `windows_file_picker ^2.0.1` 要求 `win32 ^6.3.0`，与 `share_plus: 12.0.2` 要求的 `win32 ^5.5.3` 冲突。已通知 dev-backup-picker 与 team-lead，建议改用 `file_picker: 11.0.3`（已缓存，兼容 win32 ^5.9.0，所用法 `FilePicker.platform.pickFile` / `XFile` 均可用）。
3. 为完成本任务，曾将 `apps/mobile/pubspec.yaml` 与 `apps/desktop/pubspec.yaml` 的 pin 临时改为 `11.0.3` 以解除构建阻塞。dev-backup-picker 澄清 `11.0.3` 才是其最终版本，中间态 `13.3.2` 不应保留；**当前工作区已确认恢复为 `file_picker: 11.0.3`**（两端一致），并已执行 `flutter pub get --offline` 成功。
4. 构建产生的 `apps/mobile/ios/Podfile.lock` 改动已 `git checkout --` 还原；随后队友的 pub get 未再改动它。
5. 未跟踪的 `pubspec.lock`（gitignore）当前解析到 `file_picker 11.0.3`，与 pubspec 一致。

### 2.3 临时驱动（已删除）

因无系统级点击能力，新增临时入口 `apps/mobile/lib/qa_smoke_main.dart`，以 `-t lib/qa_smoke_main.dart` 构建；驱动通过遍历 Element 树按文案/控件定位，向 `GestureBinding` 投递 `PointerDownEvent/PointerUpEvent` 完成等效点击，并用 `RenderRepaintBoundary.toImage()` 保存每步截图到模拟器容器 `Documents/qa-sim-shots/`。共迭代 6 次（修正导览遮挡、底栏命中、词卡弹层关闭、异步加载等待、全屏路由返回），最终驱动日志显示 `DONE`、无异常。**该临时文件已删除**；最终安装的是重新构建的 `lib/main.dart` 正式入口包。

## 3. UI 冒烟结果（模拟器实测）

| 项目 | 判定 | 观察 | 截图 |
| --- | --- | --- | --- |
| 冷启动 | 通过 | `simctl launch` 后 4s 截图显示「今日」页与 1/6 步新用户导览遮罩（欢迎词光、跳过 / 下一步） | `screenshots/ios-sim-cold-start-2026-12-03.jpg` |
| 导览跳过 | 通过 | 点「跳过」后遮罩消失，进入「今日」主页（复习 0 / 新词 10 / 约 9 分钟） | 未单独存档（与冷启动主页同） |
| tab 1 图鉴 | 通过 | 「单词图鉴」页，网格/列表/星图切换与词卡列表可见 | `screenshots/ios-sim-01-atlas.jpg` |
| 词卡弹层 | 通过 | 点击首个词卡弹出 `library` 详情：音标、UK/US/EX 发音、释义、例句 | `screenshots/ios-sim-02-word-card-sheet.jpg` |
| tab 2 书房·短文 | 通过 | 异步加载后显示「短文列表 732 篇 · 已练 0」、CEFR 筛选与文章卡片（The Blue Book Box 等） | `screenshots/ios-sim-03b-read-short-loaded.jpg` |
| 书房·原版书入口 | 通过 | 「原版书」tab 已落地并显示「书房 · 在原版书里，慢慢读。」、`小王子 / 27 章` 与「即将上架」书单（老人与海、傲慢与偏见）。测试期间 dev-books-entry 完成了 BooksView 嵌入 | `screenshots/ios-sim-04-read-books.jpg` |
| 短文正文页 | 通过 | 从短文列表点入「The Blue Book Box / 蓝色书架」，显示 10 个重点词与正文逐词高亮 | `screenshots/ios-sim-05-article.jpg` |
| tab 3 练习 | 通过 | 「打字练习」加载完成后显示 单词/句子/听写、最近学过/错词本/收藏、1/10 题与输入框 | `screenshots/ios-sim-06b-practice-loaded.jpg` |
| tab 4 我的（设置入口） | 部分通过 | 「我的星空」页可达，统计/热力图/阅读活跃度可见；外观/学习/考试/数据等设置分区在列表下方，驱动中 `Scrollable.ensureVisible` 未命中「设置」标题，**未逐项点击验证** | `screenshots/ios-sim-07-me-settings.jpg` |
| tab 0 今日 | 通过 | 从其他 tab 回到「今日」，内容与冷启动主页一致 | 未单独存档 |
| 学习页 `/learn` | 通过 | 从「今日」点「开始学习」进入全屏学习页：`library` 题、进度 1/20、发音按钮、释义与例句；点左上角 X 可返回 | `screenshots/ios-sim-09-learn.jpg` |

说明：点击为驱动合成的 Flutter 指针事件，不是人手触摸；截图为驱动 `RepaintBoundary` 截图（402×874）和 `simctl io screenshot`（492×1064）。短文/原版书/练习页首次进入约 1–2 秒内为 loading spinner，等待 5–6 秒后加载完成，属正常异步加载，不计缺陷。

## 4. `docs/verification.md` §13 六场景逐条判定

| 场景 | 模拟器可覆盖 | 本次判定 | 原因 / 未执行说明 |
| --- | --- | --- | --- |
| §13.1 锁屏连续朗读 30 分钟 | **不可覆盖** | 未执行，待真机 | 模拟器无真实锁屏媒体会话与 30 分钟后台续航/能耗语义；Organizer Energy/Crashes 仅真机可用；本次为 Debug 模拟器包（§13 要求 Release/Profile） |
| §13.2 Control Center / 锁屏播放控制 | **不可覆盖** | 未执行，待真机 | 模拟器不能真实调出锁屏媒体卡与 Control Center；本次 GUI 点击能力亦不可用；`MPRemoteCommandCenter` 行为只能在真机验证 |
| §13.3 后台切 App 再返回 | **不可覆盖** | 未执行，待真机 | `simctl terminate/launch` 不是 iOS 后台/前台切换，无法检验后台音频不中断、回前台状态同步与系统内存回收 |
| §13.4 来电 / Siri / 拔蓝牙耳机打断 | **不可覆盖** | 未执行，待真机 | 模拟器无法产生来电、Siri、物理耳机拔出等真实中断源；`AudioSessionCoordinator` 的 1 秒内暂停与「不自动续播」设计只能在真机确认 |
| §13.5 静音开关 | **不可覆盖** | 未执行，待真机 | 模拟器没有物理静音键，`.playback` category 下静音键行为无法模拟 |
| §13.6 低电量模式 | **不可覆盖** | 未执行，待真机 | `simctl status_bar` 只能改状态栏显示，不能开启真实 Low Power Mode；Organizer 能耗/异常终止数据仅真机可得 |

**结论：六项均未在模拟器上执行，也没有任何一项被判为通过。** 模拟器仅验证了「App 可安装 / 可启动 / 主要页面与入口可达」这一层；§13 仍保持「待真机验证」状态，需按 §13 前置条件在已解锁的 iOS 真机上以 Release/Profile 构建补测，并记录锁屏卡片截图、Organizer Energy/Crashes 与耗电百分比。

## 5. 产物与清理

- 新增文档：`docs/qa/ios-simulator-stress-2026-12-03.md`（本文件）。
- 新增截图：`docs/qa/screenshots/`（9 张 JPEG，共约 624KB，均为模拟器画面）。
- 临时文件：`apps/mobile/lib/qa_smoke_main.dart` 已删除；未留测试 harness。
- 业务源码：未修改。`pubspec.yaml` 当前为队友最终版 `file_picker: 11.0.3`（两端一致），`Podfile.lock` 已还原。
- 模拟器：保持 Booted，已安装并启动正式入口包；如需释放可自行 `xcrun simctl shutdown 6A29CC5B-6AF5-4165-A9F8-8064818E6751`。
- 未执行 git commit。
