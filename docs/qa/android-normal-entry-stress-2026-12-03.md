# Android 正常入口音频复核报告（2026-12-03）

- 范围：批次 12 — 补齐 Books 正常导航入口后，用**默认入口**（无临时 harness）复核批次 11 的 DEF-01 / DEF-02，并回归用户反馈的「阅读时英文不可见」。
- 设备：
  - 干净模拟器 `qa_pixel_api35`（`sdk_gphone64_arm64` / Android 15 / 无 MIUI），串口 `emulator-5554`。
  - 物理机 `23113RKC6C`（Redmi / MIUI / Android 16 / API 36），无线 ADB `192.168.0.26:37493`。
- 构建：`flutter build apk --debug --no-pub`（默认入口 `lib/main.dart`），安装包 `com.example.word_atlas_mobile`。Debug 构建绕过 release 授权闸门，未使用 `CONTENT_LICENSE` 或任何 harness。
- 时间：2026-12-03 13:26 – 14:05 CST。
- 约束：未改产品代码以外的文件；本轮修复 `reader_audio.dart` 与 `chapter_page.dart`，未 git commit。所有时长均为**缩短版**，不冒充 §8 完整 30 min / 1 h 通过。

## 1. 正常 UI 路径与入口验证

两台设备均从桌面图标冷启动，未使用 deep link 或测试入口：

1. 跳过首次导览（若出现）。
2. 底部「书房」→ 顶部「原版书」子 tab。
3. 书架显示「小王子 / 27 章」→ 章节列表。
4. 第 1 章「蟒蛇与帽子」→ 章节阅读页 → 底部「播放」。

入口结论：两端均可正常到达，`BooksView` 内嵌无双层 Scaffold/AppBar；`uiautomator` 可见「朗读控制 · 第 1 句，共 46 句」与播放/上一句/下一句控件。

## 2. DEF-01：PLAYING 但句子停滞（已复现并修复）

### 2.1 修复前证据

模拟器首次播放（蓝牙误连导致一次 `ERROR: Bluetooth audio disconnected`，关闭蓝牙后重试）：

```text
state=PlaybackState {state=PLAYING(3), position=37758, ...}
content-desc="朗读控制&#10;第 2 句，共 46 句"
logcat: AudioTrack: stop(18): called with 1664640 frames delivered
```

冷启动复测（无蓝牙干扰）：

```text
13:37:05  PLAYING position=1989  第 1 句 / 46
13:38:08  PLAYING position=1989  第 1 句 / 46
13:39:10  PLAYING position=1989  第 1 句 / 46
13:40:13  PLAYING position=1989  第 1 句 / 46
```

两次都表现为：媒体会话保持 PLAYING、position 停在句边界、句子序号不再推进、无新的 AudioTrack start。与批次 11 在 MIUI 真机观察到的 `37756 / 第 3 句` 属同一现象，**不是 MIUI 特例**。

### 2.2 根因

`packages/feature_books/lib/src/reader_audio.dart` 的 `play()` 原实现：

```dart
await _player.play();
if (gen != _generation || _disposed) return;
_status = ReadingStatus.playing;
```

`just_audio` 的 `play()` Future 在**播放结束或暂停时**才完成，而不是开始播放时。于是：

- 句子播完时 `completed` 事件先到，但此时 `_status` 仍是 `loading`，`_onPlayerState` 直接忽略；
- 随后 `await _player.play()` 返回，才把状态置为 `playing`，但已无 `completed` 事件可消费；
- 若 position 流没有恰好越过 `t1`，`_advanceAfterGap()` 也不会触发 → 表现为 PLAYING + position 冻结。

同一时序也解释了 DEF-02：暂停时 `_player.play()` 的 Future 完成，旧代码可能在暂停后继续走完后续分支并重新 publish `playing: true`，导致媒体会话自行回到 PLAYING。

### 2.3 修复

`reader_audio.dart` 改为先提交 `playing` 状态，再让播放 Future 在后台运行：

```dart
_status = ReadingStatus.playing;
notifyListeners();
_publish();
unawaited(
  _player.play().catchError((Object _) {
    if (gen != _generation || _disposed) return;
    _loadedUrl = null;
    _status = ReadingStatus.unavailable;
    notifyListeners();
    _publish();
  }),
);
```

`_onPlayerState` 的 `completed` 分支因此能在 `playing` 状态下正常触发 `_advanceAfterGap()`；`_advancing` 仍防止 position 与 completed 双触发。

### 2.4 修复后证据

模拟器（冷启动、正常 UI、连续播放）：

```text
13:43:10  PLAYING position=5820   第 17 句 / 46
13:44:15  PLAYING position=23220  第 31 句 / 46
13:45:19  PAUSED  position=32495  第 46 句 / 46
13:46:22  PAUSED  position=32495  第 46 句 / 46
```

物理机 MIUI（冷启动、正常 UI、连续播放）：

```text
13:53:26  PLAYING position=5820   第 17 句 / 46
13:54:30  PLAYING position=0      第 31 句 / 46
13:55:32  PAUSED  position=32480  第 46 句 / 46
13:56:35  PAUSED  position=32480  第 46 句 / 46
```

position 在切换句子音频后归零属句级播放器语义；关键判据是**句子序号持续推进、章末自然暂停**。两台设备均从 1 → 17 → 31 → 46，DEF-01 不再复现。

## 3. DEF-02：暂停静置后自行 PLAYING / FGS 被拒（已修复并复核）

模拟器修复后操作：播放 25 s → `keyevent 127` 暂停 → 静置 3 分钟 → `keyevent 126` 恢复。

| 时刻 | media_session | FGS | wakelock |
| --- | --- | --- | --- |
| 暂停 +3 s | PAUSED(2), position=22881 | 退出前台 | `REL AudioService` |
| +1 min | PAUSED, 22881 | 未回前台 | REL |
| +2 min | PAUSED, 22881 | 未回前台 | REL |
| +3 min | PAUSED, 22881 | 未回前台 | REL |
| 恢复 +5 s | PLAYING(3), position=24200 | `isForeground=true types=0x2` | 重新获取 |

静置 3 分钟内**未再自行回到 PLAYING**；恢复播放能重新进入前台，logcat 未出现 `ForegroundServiceStartNotAllowedException` 或 `DENIED`。判定：缩短版通过；完整 1 小时静置与 Android 16 真机长时行为仍待人工按 §8.2 复跑。

## 4. 回归：阅读页英文不可见（已修复）

用户反馈「阅读时英文看不到，只能看到中文」。真机截图确认：英文正文渲染为白色，与浅色背景重合；中文因显式设置 `onSurface` 正常。

根因：`chapter_page.dart` 的 `_english()` 使用 `RichText`，其基础 `TextStyle` 未设置 `color`。`RichText` 不继承 `DefaultTextStyle`，底层按白色默认渲染；中文 `_zh()` 有显式颜色，所以出现「只剩中文」。

修复：英文基础样式与中文统一取 `Theme.of(context).colorScheme.onSurface`。真机截图复验：英文正文为深色、清晰可读，高亮句与普通句均正常。前后截图：
- `docs/qa/screenshots/android-reader-english-before.jpg`
- `docs/qa/screenshots/android-reader-english-fixed.jpg`

## 5. 判定汇总

| 项 | 状态 | 说明 |
| --- | --- | --- |
| Books 正常 UI 入口 | ✅ | 书房 → 原版书 → 小王子 → 第 1 章，两端可达 |
| DEF-01 句子停滞 | ✅ 已修（缩短版） | 模拟器 + MIUI 真机均从 1→17→31→46；根因为 `await play()` 时序 |
| DEF-02 暂停自恢复 | ✅ 已修（缩短版） | 暂停 3 min 保持 PAUSED、FGS 释放；恢复后 PLAYING + FGS 正常 |
| 阅读页英文可见性 | ✅ 已修 | `RichText` 补 `onSurface`，真机截图复验 |
| §8.1 锁屏 30 min | ⚠️ 未完整执行 | 本轮未锁屏跑满 30 min |
| §8.3 划掉最近任务 | ⚠️ 未执行 | 需真人手势 |
| §8.4 becoming noisy | ⚠️ 未执行 | 需真实拔耳机/断蓝牙 |
| §8.5 低电量 10 min | ⚠️ 未执行 | 本轮未开低电量模式 |

## 6. 复现命令

```bash
PKG=com.example.word_atlas_mobile
adb -s <serial> shell dumpsys media_session | grep 'state=PlaybackState'
adb -s <serial> shell dumpsys activity services $PKG | grep -i isForeground
adb -s <serial> shell dumpsys power | grep -i ryanheise
adb -s <serial> shell uiautomator dump /sdcard/ui.xml
adb -s <serial> shell cat /sdcard/ui.xml | grep -oE 'content-desc="[^"]*第 [0-9]+ 句[^"]*"'
adb -s <serial> logcat -d | grep -E 'AudioTrack: start|AudioTrack: stop|MediaCodec'
```

## 7. 结论与边界

- DEF-01 / DEF-02 的根因是同一处 `play()` Future 时序错误，已在共享 `reader_audio.dart` 修复；模拟器与 MIUI 真机正常 UI 复核通过（缩短版）。
- 本次不使用 harness，入口能力已由 Books 正常导航提供。
- 未完成项：§8.1 完整 30 min、§8.3 真人划卡、§8.4 拔耳机、§8.5 低电量 10 min；以及真人听感（是否吞句、音量）无法由 adb 判定。上述均不得记为通过。
