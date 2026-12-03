# Android 真机音频前台服务压测报告（2026-12-03）

- 范围：`docs/verification.md` §8.1–§8.5（书房朗读 Android 前台服务五场景）。
- 执行人：dev-android-stress-3（自动化部分）；需真人手势 / 硬件操作的部分未执行。
- 总起止：2026-12-03 11:32:20 +0800 → 12:01:18 +0800。
- 约束遵守：仅新增本报告与一个**临时** harness entrypoint（已删除）；未改源码 / pubspec / 既有验收文档；未 git commit。收尾时 git 工作树干净。
- **入口声明**：本次所有真机场景均由**临时 harness 启动，非正常 UI 路径**。当前仓库 `BooksPage` / `BookChaptersPage` 无导航入口、「原版书」tab 为 WIP 占位，无法通过正常 UI 进入「章节 → 开始朗读」。harness 仅在一次性 entrypoint 中直接构造 `ChapterPage(bookId: 'the-little-prince', chapter: 1, titleZh: '蟒蛇与帽子')` 以拉起真实朗读引擎与前台服务，**不构成、也不应被记作正式导航能力**。harness 文件 `apps/mobile/lib/stress_main.dart` 已于 12:01 后删除。

## 1. 设备、环境与 APK 来源

| 项 | 值 |
| --- | --- |
| 设备型号 | `23113RKC6C`（`ro.product.model`），`product=vermeer`，MIUI |
| 系统 | Android 16 / API 36（`ro.build.version.release=16`、`ro.build.version.sdk=36`） |
| 连接 | `adb -s 192.168.0.26:37493`（无线 ADB，优先使用）；另有 TLS 无线目标 `adb-8c9cf729-xvKuGK`，未使用 |
| Flutter | 3.47.8（PATH 前置 `/Users/lee/fvm/versions/3.47.8/bin`） |
| 构建类型 | Release（`flutter build apk --release --no-pub -t lib/stress_main.dart`） |
| 构建起止 | 11:32:20 → 11:36:10 +0800（首次 11:32 失败为 harness 编译错误，修正后重建成功） |
| 安装包 | `com.example.word_atlas_mobile`，versionCode 1 / versionName 1.0，target/compileSdk 36 |
| APK 大小 / 摘要 | 53,942,044 字节；SHA-256 `90db35fb79d17744cf0af012486a94ae00390ed1ad5d470cc7ca9c511723f90d` |
| 安装方式 | `adb -s 192.168.0.26:37493 install -r <apk>` → `Success` |

**APK 来源决策**：本地 `apps/mobile/build/app/outputs/flutter-apk/app-release.apk`（2026-12-02 11:59，62,647,736 字节）早于批次 7 的 INTERNET 修复，**未信任、未安装**；GitHub Release `v1.0.0-rc.3` 的 APK 虽为 CI 产物，但本轮必须改用自定义 entrypoint 构建 harness，故**未下载使用**。压测结束后已用默认入口 `flutter build apk --release --no-pub` 重建普通 release APK，覆盖构建产物目录中的 harness 包。

**权限校验（安装前，aapt2）**：`/Users/lee/Library/Android/sdk/build-tools/36.0.0/aapt2 dump permissions <apk>`

```text
uses-permission: name='android.permission.INTERNET'
uses-permission: name='android.permission.WAKE_LOCK'
uses-permission: name='android.permission.FOREGROUND_SERVICE'
uses-permission: name='android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK'
uses-permission: name='android.permission.ACCESS_NETWORK_STATE'
```

安装后 `dumpsys package com.example.word_atlas_mobile` 显示 `android.permission.INTERNET: granted=true`、`android.permission.FOREGROUND_SERVICE: granted=true`。**INTERNET 修复存在且已生效**。

**启动与前置确认**：harness 启动后经 `uiautomator dump` 确认章节页加载成功（`第 1 章 · 蟒蛇与帽子`、`第 1 句，共 46 句`、`朗读控制`）；点击播放按钮后：

```text
$ adb shell dumpsys activity services com.example.word_atlas_mobile | grep -i isForeground
    isForeground=true foregroundId=1124 types=0x00000002 foregroundNoti=Notification(channel=tech.0xlei.wordatlas.audio ...)
$ adb shell dumpsys notification --noredact | grep 书房朗读
    ... NotificationChannel{mId='tech.0xlei.wordatlas.audio', mName=书房朗读, ...}
$ adb shell dumpsys media_session | grep 'state=PlaybackState'
    state=PlaybackState {state=PLAYING(3), position=1986, ...}
```

`types=0x00000002` 即 `mediaPlayback`，通知渠道名为「书房朗读」，媒体会话处于 PLAYING。

**观察命令统一前缀**：

```bash
PKG=com.example.word_atlas_mobile
adb -s 192.168.0.26:37493 shell dumpsys activity services $PKG | grep -i isForeground
adb -s 192.168.0.26:37493 shell dumpsys media_session | grep -A14 'media-session com.example.word_atlas_mobile'
adb -s 192.168.0.26:37493 shell dumpsys power | grep -i ryanheise
```

---

## 2. §8.1 锁屏连续朗读（缩短版）

- 清单要求 30 分钟，实际执行 **5 分钟**（11:41:52 → 11:46:49 +0800），未覆盖部分：**25 分钟长时常驻、每 10 分钟采样、30 分钟耗电对照基线**。
- 执行状态：**部分执行**；前台服务维度通过，进度连续性存在异常（见 DEF-01）。

采样轨迹（每次均在同一前台服务记录上）：

| 时刻 | 屏幕 | `isForeground` | `media_session` | 应用唤醒锁 | 电量 |
| --- | --- | --- | --- | --- | --- |
| 11:41:52（锁屏前） | Awake | `true`, `types=0x2` | PLAYING | `AudioService` ACQ | 11% |
| 11:41:55（键 26 后 2s） | **Dozing** | — | — | — | — |
| 11:42:52（+1min） | Awake | `true`, `types=0x2` | PLAYING | `AudioService` ACQ | 11% |
| 11:44:51（+3min） | Awake | `true`, `types=0x2` | PLAYING | `AudioService` ACQ | 11% |
| 11:46:49（+5min） | Awake | `true`, `types=0x2` | PLAYING | `AudioService` ACQ | 11% |

关键输出：

```text
      isForeground=true foregroundId=1124 types=0x00000002 foregroundNoti=Notification(channel=tech.0xlei.wordatlas.audio ...)
      state=PlaybackState {state=PLAYING(3), position=37756, buffered position=0, speed=1.0, ...}
  PARTIAL_WAKE_LOCK 'com.ryanheise.audioservice.AudioService' ACQ=-4m58s918ms LONG (uid=10578 pid=25570 pkg=com.example.word_atlas_mobile)
  12-03 11:42:03.156 - 10578 (...) - REL com.ryanheise.audioservice.AudioService
  12-03 11:42:05.769 - 10578 (...) - ACQ com.ryanheise.audioservice.AudioService (partial)
```

**结论**：前台服务常驻、通知存续、`mediaPlayback` 类型、单条应用唤醒锁、电量无异常——这些**通过**；但 5 分钟结束时 `uiautomator` 显示句子仍停在「第 3 句，共 46 句」，且 12 秒 logcat 窗口内**无 AudioTrack start / MediaCodec 解码活动**，即实际音频未推进（DEF-01）。综合判定为 **部分通过 / 待人工复核**。

环境说明：按电源键后设备瞬间进入 `Dozing`，但随后各采样点均回到 `Awake`（MIUI 自动化行为），**无法保证屏幕全程熄灭**，锁屏时长这一条件未被严格控制。

---

## 3. §8.2 通知栏暂停后前台服务释放（缩短版）

- 清单要求静置 1 小时，实际执行 **5 分钟**（11:48:47 → 11:53:54 +0800），未覆盖部分：**55 分钟静置、1 小时后单次检查**。
- 执行状态：**部分执行**；暂停瞬间行为符合预期，静置期间出现异常（见 DEF-02）。

| 时刻 | 操作 | `media_session` | 服务前台 | 应用唤醒锁 |
| --- | --- | --- | --- | --- |
| 11:48:47 | `keyevent 127`（强制暂停） | PAUSED | **NOT FOREGROUND** | 11:48:41 `REL` |
| 11:50:53（+2min） | 无操作 | **PLAYING** | NOT FOREGROUND | 仍为 `REL` |
| 11:53:54（+5min） | 无操作 | **PLAYING** | NOT FOREGROUND | 仍为 `REL` |
| 11:54:05 | `keyevent 126`（恢复播放） | PAUSED | NOT FOREGROUND | 仍为 `REL` |

暂停瞬间的正向证据：

```text
$ adb shell dumpsys activity services com.example.word_atlas_mobile | grep -i isForeground
  NOT FOREGROUND                      # 服务仍在（ServiceRecord 存在），但已退出前台
$ adb shell dumpsys media_session | grep 'state=PlaybackState'
      state=PlaybackState {state=PAUSED(2), position=37752, ...}
$ adb shell dumpsys power | grep -i ryanheise | tail -1
  12-03 11:48:41.083 - 10578 (...) - REL com.ryanheise.audioservice.AudioService
```

静置 5 分钟后的反向证据（11:54:21 完整服务记录）：

```text
  * ServiceRecord{... com.example.word_atlas_mobile/com.ryanheise.audioservice.AudioService}
    uidState: LAST
    startRequested=false delayedStop=false stopIfKilled=true callStart=false lastStartId=5
    startForegroundCount=5
    infoAllowStartForeground=[... uidState: LAST ... code: DENIED; ... getFgsAllowStart=DENIED ...]
    (无 isForeground=true 行)
  media_session: state=PlaybackState {state=PLAYING(3), position=37755, ...}
```

**结论**：
- `androidStopForegroundOnPause: true` 生效：暂停后服务退出前台、wakelock 释放、媒体会话 PAUSED——**通过**。
- 「静置期间保持暂停」与「恢复播放可正常重新进入前台」——**失败**：静置中媒体会话自行变回 PLAYING（应用回到前台后句子计数从 3 推进到 7，说明确有恢复播放），但服务 `startForeground` 被系统以 `code: DENIED` / `uidState: LAST` 拒绝，未重新进入前台、wakelock 未重新获取。
- 未捕获到 `ForegroundServiceStartNotAllowedException` 的显式 logcat 行，但 `dumpsys` 已给出 FGS 启动被拒的系统证据；不能据此记为通过。
- 综合判定：**失败（待人工复核）**。

---

## 4. §8.3 Home + 划掉最近任务

- 执行状态：**部分执行**（HOME 与最近任务枚举成功，划掉手势未能可靠注入）。
- 起止：11:55:14 → 11:57:00 +0800。

已执行：

```bash
adb shell input keyevent 3       # HOME，成功
adb shell input keyevent 187     # 最近任务，成功
adb shell uiautomator dump /sdcard/recents.xml
# 识别到卡片 content-desc="word_atlas_mobile,未加锁"
adb shell input swipe 376 2200 376 700 500     # 尝试划掉
```

`dumpsys activity recents` 显示存在一个隐藏任务：

```text
mHiddenTasks=[Task{b516f5b #1193 type=standard I=com.example.word_atlas_mobile/.MainActivity}]
  * Recent #1: Task{bdf59a9 #1365 type=standard I=com.example.word_atlas_mobile/.MainActivity}
```

划掉手势后复查：`pidof` 仍为 `25570`，`media_session` 仍为 `PLAYING(3)`，服务仍 `isForeground=true`；`logcat -t 1000 | grep -i onTaskRemoved` **无输出**。

**结论**：HOME / 最近任务进入已执行；MIUI 自定义最近任务卡片无法通过 `input swipe` 稳定划掉（多次滑动仅翻页或位移），**未触发 `onTaskRemoved`**，无法判定停止行为。判定为 **需人工**（真人手势划掉卡片，并抓取 `adb logcat -s AudioService:D AudioServicePlugin:D flutter:D` 中的 `onTaskRemoved`）。

> 环境副作用：调试过程中最近任务列表被多次翻页/滑动，可能影响了同设备上其他 App 的任务卡片位置；已在报告中如实标注，未做进一步清理。

---

## 5. §8.4 拔耳机 / becoming noisy

- 执行状态：**未执行（真机）**；仅静态核对通过。
- 原因：`adb` 无法可靠注入拔耳机 / 断蓝牙事件。

静态路径（`packages/feature_books/lib/src/audio_session_config.dart`）：

```dart
session.becomingNoisyEventStream.listen((_) => _markInterrupted());
// _markInterrupted(): _interrupted = true; _notify();
// ReadingEngine._onSystemInterrupt(): interrupted → active → pause() → _publish(playing:false)
// BooksBackgroundAudio.publish(playing:false) → 通知切换「播放」按钮；audio_service 按 androidStopForegroundOnPause 退出前台
```

`interruptionEventStream` 同步订阅，`begin` 标记中断、`end` 不自动续播；`handleInterruptions: false`（`reader_audio.dart:104`）关闭 just_audio 内建处理，避免二次恢复。

**结论**：静态订阅与暂停链路完整，判定 **通过（静态）**；真机 1 秒内暂停、不外放、`media_session=PAUSED`、前台服务释放四项均 **待人工**。

---

## 6. §8.5 低电量 / 省电模式（缩短版）

- 清单要求 10 分钟，实际执行 **4 分钟**（11:57:17 → 12:01:18 +0800），未覆盖部分：**6 分钟剩余时长、每 3 分钟通知/进度人工观察**。
- 执行状态：**部分执行**。

```bash
adb shell settings put global low_power 1     # low_power=1
adb shell settings put global low_power 0     # 结束恢复，low_power=0
```

| 时刻 | low_power | `isForeground` | `media_session` | 电量 |
| --- | --- | --- | --- | --- |
| 11:57:17 | 1 | `true`, `types=0x2` | PLAYING | 11% |
| 11:59:15（+2min） | 1 | `true`, `types=0x2` | PLAYING | 11% |
| 12:01:16（+4min） | 1 | `true`, `types=0x2` | PLAYING | 11% |
| 12:01:18 | 0（已恢复） | — | — | — |

**结论**：低电量模式下服务持续前台、通知未消失、媒体会话保持 PLAYING、电量无异常——前台服务维度**通过**；但结束后复查未发现 AudioTrack/解码活动，句子推进情况未能确认（同 DEF-01），且本场景未做锁屏与人工进度观察。判定为 **部分通过 / 待人工复核**。

---

## 7. 缺陷与观察记录

| 编号 | 类型 | 现象与证据 | 判定 |
| --- | --- | --- | --- |
| DEF-01 | 功能异常（待复核） | 播放中媒体会话保持 `PLAYING(3)`、服务 `isForeground=true`、唤醒锁持有，但实际无 `AudioTrack: start` / `MediaCodec` 解码活动，句子计数 5 分钟停在「第 3 句，共 46 句」（§8.1）。执行 `keyevent 85` 两次（暂停→恢复）后立即出现 `AudioTrack: start(742)`、MediaCodec Stats，并推进到「第 4 句」 | **失败 / 待人工复核**；harness 直达 + MIUI 环境，需确认是否产品缺陷 |
| DEF-02 | 前台服务状态失配 | 暂停静置期间媒体会话自行回到 PLAYING（未有人为操作），服务退出前台且 `infoAllowStartForeground` 显示 `uidState: LAST`、`code: DENIED`、`getFgsAllowStart=DENIED`、`startRequested=false`，无 wakelock；恢复播放亦未重新进入前台（§8.2） | **失败 / 待人工复核**；Android 16 后台启动 FGS 限制，需确认产品侧是否需申请豁免或前台化 |
| OBS-03 | 测试方法限制 | MIUI 最近任务卡片无法用 `adb input swipe` 稳定划掉，多次滑动仅翻页；未捕获 `onTaskRemoved` | 环境因素，§8.3 需人工 |
| OBS-04 | 环境噪声 | logcat 持续出现 `KEYCODE_VOLUME_DOWN`（`keyCode:25`，`repeatCount` 达 272+，`downTime` 持续十余秒），非本任务注入；音频路由为 `AUDIO_DEVICE_OUT_REMOTE_SUBMIX` | 环境观察，不影响 dumpsys 判定，但影响「是否可听」的人工判断 |
| OBS-05 | 构建告警 | `flutter build apk --release` 提示 `share_plus` 使用 KGP、未来 Flutter 可能拒绝构建 | 既有告警，与音频无关，未改代码 |

---

## 8. 汇总表

| 场景 | 执行状态 | 时长（实际 / 清单） | 结论 |
| --- | --- | --- | --- |
| §8.1 锁屏连续朗读 | 部分执行 | 5min / 30min | 前台服务常驻通过；进度停滞异常（DEF-01），部分通过 / 待人工 |
| §8.2 暂停后前台服务释放 | 部分执行 | 5min / 1h | 暂停瞬间通过；静置自动恢复且 FGS 被拒（DEF-02），**失败 / 待人工** |
| §8.3 划掉最近任务 | 部分执行 | — | HOME/最近任务已执行；手势划掉与 `onTaskRemoved` 未验证，需人工 |
| §8.4 becoming noisy | 未执行（真机） | — | 静态通过；真机需人工 |
| §8.5 低电量模式 | 部分执行 | 4min / 10min | 前台服务维度通过；进度与通知人工复核缺失，部分通过 / 待人工 |

**总体**：五个场景均未在清单规定时长下完整执行；前台服务声明、通知渠道、媒体会话基本接线正确，但**存在两处需要人工复核的失败迹象（DEF-01 播放停滞、DEF-02 暂停后 FGS 状态失配）**。不得将任何未执行场景记为通过。

---

## 9. 遗留项与后续动作

1. **恢复正常 UI 入口后重跑**：`BooksPage` / `BookChaptersPage` 导航入口补齐后，经正常 UI 进入章节朗读，复测 §8.1–§8.5，避免 harness 直达带来的状态差异。
2. **DEF-01 定位**：抓取 `ReadingEngine._onPosition` / `_advanceAfterGap` 的 Dart 日志，确认停滞是 `just_audio` 在 MIUI 上的 `positionStream` 停发，还是音频焦点丢失未被 `AudioSessionCoordinator` 捕获；重点检查 `handleInterruptions: false` 与 `audio_session` 事件覆盖是否完备。
3. **DEF-02 定位**：复现暂停→后台静置→自动恢复路径，核对 `BooksBackgroundAudio.publish()` 在 `playing=true` 时是否触发 `startForeground`，以及 Android 16 `uidState=LAST` 下 `FOREGROUND_SERVICE_MEDIA_PLAYBACK` 是否仍被拒绝；必要时评估前台化或引导用户回前台恢复。
4. **人工补做**：30 分钟锁屏连续朗读、1 小时暂停静置、划掉最近任务手势、拔耳机/断蓝牙、10 分钟低电量锁屏播放；按 §8.6 记录耗电百分比与截图。
5. 本轮**未执行** `git add` / `commit` / 任何 git 写操作；临时 harness 文件已删除，收尾时 `git status` 干净。
