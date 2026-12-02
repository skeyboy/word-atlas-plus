# iOS 真机后台音频压测报告（2026-12-02）

- 范围：`docs/verification.md` §13.1–§13.6（书房朗读 iOS 后台音频六场景），重点为 §13.4 中断设计。
- 执行人：dev-ios-stress（自动化部分）；人工交互部分未执行。
- 执行时间：2026-12-02 11:04:06 – 11:10:42 CST。
- 报告生成时间：2026-12-02 11:10:42 CST。
- 约束：仅新增本报告；未改源码 / pubspec / 已有验收文档；未 git commit。构建产生的 `project.pbxproj`、`contents.xcworkspacedata`、`Podfile.lock` 改动已还原。

## 1. 设备与环境

| 项 | 值 |
| --- | --- |
| 物理机 | Lee的iPhone（无线） |
| UDID | `00008030-0018146A2E2A802E` |
| devicectl 设备 ID | `DF2C8338-3716-5D9C-9259-B1CAAD27C5B2` |
| 机型 / 产品类型 | iPhone 11 / `iPhone12,1`（N104AP，128GB，Face ID） |
| 系统 | iOS 27.2.1（24B156） |
| 连接 | paired、localNetwork、隧道 `fd36:87c0:ae20::1`；Developer Mode 已启用 |
| 当前锁屏状态 | `passcodeRequired: true`，`unlockedSinceBoot: true`（即当前处于锁屏，需人工解锁） |
| Xcode | 27.2（27B52） |
| Flutter | 3.47.8（PATH 前置 `/Users/lee/fvm/versions/3.47.8/bin`） |
| 构建类型 | Release（`ios-release`，自动签名 team `5V2B348BBP`，bundle id `com.example.wordAtlasMobile`） |
| 产物 | `build/ios/iphoneos/Runner.app`（21.6MB；Xcode build 110.1s） |
| 未使用设备 | iPad Air（`00008103-001241600CD0801E`，未解锁 / 未开开发者模式，按要求忽略）；所有模拟器均 shutdown，且 §13 场景必须用物理机 |

## 2. 连接、构建与安装验证（已执行部分）

| 步骤 | 命令 | 起止时间 | 结果 |
| --- | --- | --- | --- |
| 设备发现 | `flutter devices` | 11:04:06 | 部分成功：无线发现 Lee的iPhone（`00008030-0018146A2E2A802E`）；iPad 因未解锁 / 未开开发者模式报 `-27`，已忽略 |
| 设备枚举 | `xcrun devicectl list devices` / `xcrun xctrace list devices` | 11:04:06 | 成功识别物理 iPhone；xctrace 将其列为 offline |
| 锁屏状态 | `xcrun devicectl device info lockState --device <UDID>` | 11:05、11:09 | 成功：确认当前锁屏，需人工解锁 |
| 设备详情 / DDI | `xcrun devicectl device info details`、`device info ddiServices --device <UDID>` | 11:05 | **失败**：DDI 无法挂载（见下方确切错误） |
| Release 构建 | `flutter build ios --release --no-pub`（于 `apps/mobile`） | 11:04:20–11:06:31 | **成功**：`✓ Built build/ios/iphoneos/Runner.app (21.6MB)`；仅警告缺少 `CFBundleShortVersionString` / `CFBundleVersion`（`apps/mobile/pubspec.yaml` 无 `version` 字段，非音频相关） |
| 安装 | `flutter install -d <UDID>` | 11:10 | **失败**：DDI 挂载失败（见下方确切错误） |
| 启动 | `timeout 90 flutter run --release -d <UDID> --no-pub` | 11:08:45–11:10:15 | **失败**：卡在 `Launching lib/main.dart on Lee的iPhone (wireless) in release mode...`，90s 超时退出（EXIT=124），日志仅 8 行，无进一步输出 |
| 截图 | `xcrun devicectl device capture screenshot --device <UDID> --destination /tmp/ios_locked.png` | 11:09 | **失败**：同一 DDI/锁屏错误；未生成图片 |
| 实时日志 | `idevicesyslog`（`/opt/homebrew/bin/idevicesyslog`） | 11:09 | **失败**：`No device found. Plug in a device or pass UDID with -u to wait for device to become available.`（设备仅走网络，非 USB） |

**确切阻塞错误（`flutter install` 输出原文）：**

```
Installing com.example.wordAtlasMobile to Lee的iPhone...
Error executing devicectl: ProcessException: Process exited abnormally with exit code 1:
ERROR: The developer disk image could not be mounted on this device. (com.apple.dt.CoreDeviceError error 12040 (0x2F08))
       DeviceIdentifier = DF2C8338-3716-5D9C-9259-B1CAAD27C5B2
       -----------------------------------------------------------------------
       NSURL = file:///Library/Developer/DeveloperDiskImages/iOS_DDI/
       -----------------------------------------------------------------------
               The operation failed because the device was still locked. (com.apple.dt.CoreDeviceError error 10003 (0x2713))
               NSLocalizedRecoverySuggestion = Unlock the device and try again.
               NSLocalizedFailureReason = The device is currently locked.
Could not install build/ios/iphoneos/Runner.app on 00008030-0018146A2E2A802E.
Install failed
```

**结论**：物理机虽被 Flutter / CoreDevice 发现且配对、隧道连通，但因**设备处于锁屏状态**，Developer Disk Image 无法挂载，导致无法安装、启动、截图或抓取日志。解锁手机必须由人工完成；CLI 无法代做。未修改任何签名配置。

## 3. 静态基线复核（已执行，非真机行为）

复核 `docs/verification.md` §13 静态基线，结论与 lead 的静态检查一致：

| 检查项 | 位置 | 结论 |
| --- | --- | --- |
| 后台音频声明 | `apps/mobile/ios/Runner/Info.plist:52-55` `UIBackgroundModes: audio`；`plutil -lint` → `OK` | 通过 |
| 自动签名 | `project.pbxproj`：`CODE_SIGN_STYLE = Automatic`、`DEVELOPMENT_TEAM = 5V2B348BBP`、三种配置 `INFOPLIST_FILE` 均指向 Runner/Info.plist（lead 已核） | 通过；实际构建未报签名错误 |
| AVAudioSession | `AudioSessionConfiguration.music()` → `.playback` + `.default`；audio_service iOS 插件只实例化 AVAudioSession 不配置会话（lead 已核） | 通过（静态） |
| 单一中断源 | `reader_audio.dart:104` `AudioPlayer(handleInterruptions: false)`，关闭 just_audio 内建 begin 暂停 / end 自动 `play()` | 通过（静态） |
| 中断协调器 | `audio_session_config.dart:30-38` 监听 `interruptionEventStream`（begin 标记，end 仅通知不续播）与 `becomingNoisyEventStream` | 通过（静态） |
| 引擎暂停 | `reader_audio.dart:346-362` `_onSystemInterrupt()`：`interrupted=true` 时对 playing/loading 调 `pause()` | 通过（静态） |
| 一次性提示 | `chapter_page.dart:485-504` / `listening_page.dart:75-87`：`_interruptNotified` 去重，仅在前台当前路由显示 SnackBar；`play()` 复位 `_interrupted` | 通过（静态） |
| 锁屏元数据 / 控件 | `background_audio.dart:149-188` 发布 `MediaItem`（title/artist/position）与 `PlaybackState`（play/pause、prev、next、seek）；`reader_audio.dart:403-416` title=章节中文标题、subtitle=当前句文本；`dispose()` / `idle()` 清空卡片 | 通过（静态） |
| 拖动进度 | `reader_audio.dart:379-401` `_seekToPosition` 按时间定位所在句并 `play()` | 通过（静态） |

**静态观察（非真机缺陷判定）**：§13.4 预期提示文案为「已中断，点按继续」，实际 i18n 为 zh「播放被系统暂停」/ en `Playback paused by the system`（`packages/localization/lib/i18n/{zh,en}.json:223`，`chapter_page.dart:499`、`listening_page.dart:87`）。行为上仍需用户手动点按播放键恢复，但文案未明示「点按继续」。记为待真机确认的文案一致性观察项，不计为已确认缺陷。

## 4. 逐场景执行记录

所有场景的「设备 / 系统 / 构建类型」均为：Lee的iPhone（`00008030-0018146A2E2A802E`）/ iOS 27.2.1（24B156）/ Release（`ios-release`）。因设备锁定、DDI 挂载失败，App 未安装/启动，**六场景全部未执行**；日志与截图路径均为「无」（截图与日志抓取亦被同一错误阻断）。下表「起止时间」为该场景计划窗口（未实际开始）。

| 场景 | 执行状态 | 起止时间 | 日志 / 截图 | 结论 |
| --- | --- | --- | --- | --- |
| §13.1 锁屏连续朗读 30 分钟 | 未执行 | 计划 30min（未开始） | 无（DDI 阻断截图与 Organizer 导出） | 待人工 |
| §13.2 Control Center / 锁屏播放控制 | 未执行 | 计划 5min（未开始） | 无 | 待人工 |
| §13.3 后台切 App 再返回 | 未执行 | 计划 6min（未开始） | 无 | 待人工 |
| §13.4 来电 / Siri 打断后恢复 | 未执行（仅静态代码路径已核，见 §3） | 计划 5min（未开始） | 无 | 待人工（静态路径通过；真机行为未验证） |
| §13.5 静音开关 | 未执行 | 计划 3min（未开始） | 无 | 待人工 |
| §13.6 低电量模式 | 未执行 | 计划 13min（未开始） | 无 | 待人工 |

### §13.4 中断设计专项核验

- 静态路径完整且自洽：`interruptionEventStream.begin → _markInterrupted → coordinator.interrupted=true → _onSystemInterrupt → engine.pause()`；`end` 分支仅 `_notify()`，**不调用 `play()`**；`becomingNoisy`（拔耳机）同样走 `_markInterrupted`；用户主动 `play()` 通过 `clearInterruption()` 复位标记。
- `handleInterruptions: false` 确保 just_audio 不再二次处理中断，避免底层自动恢复与句级 `_status` / `_word` / 通知 `playing=false` 失配。
- 一次性提示由页面层 `_interruptNotified` 去重，且在聆听页盖住章节页时只由聆听页提示，避免重复。
- **待人工验证项**（设备锁定无法触发）：① interrupt begin 后 1 秒内停止外放；② end 后不自动续播；③ UI 仅提示一次；④ 用户点按后从原句原位置续播；⑤ 锁屏卡片在暂停期间显示播放按钮。
- 无法用 CLI 注入的场景：来电、Siri、Control Center 拖动、静音键、拔蓝牙耳机——均需人工在真机操作。

## 5. 缺陷与观察记录

| 编号 | 类型 | 描述 | 判定 |
| --- | --- | --- | --- |
| OBS-01 | 环境阻塞 | 物理 iPhone 锁屏导致 DDI 挂载失败（error 12040 / 10003），安装、启动、截图、日志全部不可用 | 阻塞项，非 App 缺陷；需人工解锁后重跑 |
| OBS-02 | 构建警告 | `apps/mobile/pubspec.yaml` 无 `version` 字段，`flutter build ios` 警告缺少 `CFBundleShortVersionString` / `CFBundleVersion` | 非音频相关；本次未改 pubspec（按约束） |
| OBS-03 | 文案一致性 | §13.4 预期「已中断，点按继续」，实际为「播放被系统暂停」/ `Playback paused by the system` | 静态观察，待真机确认；不判为已确认缺陷 |

## 6. 汇总表

| 项 | 状态 |
| --- | --- |
| 设备发现 / 配对 | 通过（Flutter 无线发现 + devicectl paired/connected） |
| DDI 挂载 / 安装 / 启动 | **失败**（设备锁定，error 12040 / 10003） |
| iOS Release 构建 | 通过（Runner.app 21.6MB） |
| 静态基线 / §13.4 代码路径 | 通过 |
| 六场景真机执行 | 全部未执行 / 待人工 |
| 已确认 App 缺陷 | 无（无法到达可判定状态） |

## 7. 解除阻塞与后续动作

1. 人工解锁 `Lee的iPhone`（`00008030-0018146A2E2A802E`），保持屏幕解锁并靠近 Mac；确认 Developer Mode 仍启用。
2. 解锁后重跑：`flutter install -d 00008030-0018146A2E2A802E`（或 `flutter run --release -d 00008030-0018146A2E2A802E`），再用 `xcrun devicectl device capture screenshot` 与 `xcrun devicectl device info apps` 验证安装。
3. 按 §13.1–§13.6 逐场景人工执行，补充：起止时间、锁屏卡片截图、Organizer Energy/Crashes、耗电百分比、Device Logs 中 `AVFoundation` / `AudioService` / `word_atlas` 关键字片段。
4. 重点补做 §13.4 的 1 秒暂停、不自动续播、一次性提示、手动恢复四项真机验证，并核对 OBS-03 文案。
