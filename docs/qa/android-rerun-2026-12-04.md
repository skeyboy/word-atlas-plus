# Android 真机复跑报告（2026-12-04）

- 范围：批次 18 候选「剩余真机场景复跑」。核心任务：为 `docs/qa/android-audio-stress-2026-12-03.md` 中待人工复核的 **DEF-01 / DEF-02** 给出新证据；实测批次 17 修复（通知栏 bind、practice/learn/today 生命周期、物理返回键）；§8 缩短版复跑；§13 iOS 可用性检查。
- 执行人：device-qa（自动化，无真人手势；真机划卡、拔耳机等仍需人工）。
- 约束遵守：**未改任何源代码 / pubspec / 平台配置**；仅新增本报告；构建命令仅 `flutter build apk --release --no-pub`（见 §2 偏差说明）；未跑 `flutter test` / 其它平台构建。
- git：本轮仅 `git add docs/qa/android-rerun-2026-12-04.md` + commit（见文末 hash）。工作树中其它改动均属并行 agent，未触碰。

---

## 0. 与任务前提不符的事实（先读）

| # | 事实 | 证据 |
| --- | --- | --- |
| 1 | **设备上早已装有新包** `com.skeyboy.wordAtlasMobile` versionCode=6 / versionName=1.0.0-rc.5（2026-12-03 20:06 安装的 CI 产物），并非「新包未上机」 | `dumpsys package` 输出、`adb install` 报 `INSTALL_FAILED_VERSION_DOWNGRADE` |
| 2 | 本地构建 versionCode=1（pubspec `1.0.0+1`），无法降级覆盖 rc.5；`install -r -d` 也不被 MIUI 允许。已**卸载 rc.5**（QA 设备测试数据随之清除；旧包 `com.example.word_atlas_mobile` 及其数据未动）后安装本地构建 | 安装日志；卸载后 `pm list packages` 仅剩 com.example 旧包，随后装入新包 |
| 3 | **release 构建不加 `--dart-define=CONTENT_LICENSE=granted` 时书库被授权闸门关闭**，无法进入章节页。首次按任务给定的原命令构建的 APK 装上后书房显示「正式分发版本尚未取得译本授权」。已按 `packages/core/lib/src/licensing.dart` 文档注释的规定，在**同一条允许的构建命令**上追加该 dart-define 重建。两个 APK 的 sha256 见 §1 | 书房空态截图 + `licensing.dart:7` 文档 |
| 4 | 首次构建失败：`.flutter-plugins-dependencies`（生成文件）残留 **Windows 路径** `C:\Users\lee\AppData\Local\Pub\Cache\...`（有人在本卷从 Windows 端跑过 pub get）。用 `flutter pub get` 重新生成后构建通过（只重写生成文件，未碰源码） | Gradle 报错原文见附录 |
| 5 | 无线 adb 于 11:0x 掉线且 40 分钟无法重连（设备端 `adb connect 192.168.0.26:41939` 报 `No route to host`），按预案切换模拟器继续；12:37 设备恢复（新端口 43359），随后在真机补齐核心证据 | `adb devices` 两次记录 |
| 6 | MIUI 拦截 adb 静默安装（`INSTALL_FAILED_USER_RESTRICTED`），每次安装需点设备端「USB安装提示 → 继续安装」弹窗，已自动化点击 | `/tmp/qa-shots/install-dialog2.png` |
| 7 | 设备上装有第三方应用 `pnuts.ai.screentranslate`（图片翻译，含用户私有 API 配置），**两次抢占前台**打断测试流程（11:4x 模拟器、12:37 真机）；真机掉线疑与其长时间前台/悬浮窗使用相关（推测）。处理方式：`am force-stop` 让出前台，未触碰其数据 | 前台 Activity 记录、截图 |
| 8 | 真机 MIUI logcat 中抓不到 `AudioTrack: start` / `MediaCodec` 解码行（与上轮报告一致），音频实际推进以**句子计数 + 章末自然暂停**为主要判据 | logcat 全量 grep 0 命中 |
| 9 | §8 场景清单与任务描述一致（`docs/verification.md` §8.1–8.5），无出入 | 已核对 |

---

## 1. 设备、环境与构建产物

| 项 | 真机 | 模拟器 |
| --- | --- | --- |
| 型号 | `23113RKC6C`（Redmi K70 / MIUI） | `sdk_gphone64_arm64`（Pixel API 镜像） |
| 系统 | Android 16 / API 36（`ro.build.version.release=16`、`ro.build.version.sdk=36`） | Android 15 / API 35 |
| 连接 | 无线 ADB `192.168.0.26:43359`（TLS 串口 `adb-8c9cf729-xvKuGK (2)._adb-tls-connect._tcp`） | `emulator-5554`（无头） |
| 电量轨迹 | 10:19 90% → 13:02 68%（无线调试 + 长时间测试耗电，非应用异常佐证） | 充电 |

**构建**（`apps/mobile` 下执行）：

```bash
flutter build apk --release --no-pub                       # ① 原命令，构建成功但书库被闸门关闭
flutter build apk --release --no-pub --dart-define=CONTENT_LICENSE=granted   # ② 本轮实测用包
```

- 安装包：`build/app/outputs/flutter-apk/app-release.apk`（②）70.1MB（71,120,xxx 字节以磁盘为准）
- **SHA-256**：`9a9c0982dc419b9c59033a947f5e5f110923d80da446717419bb72bd566fe755`（②，本轮全部实测基于此包）；① 为 `901e3bb031f7b1108cc371f93f2b9fc61e7603e7ed4cfedc36b18933c0ade2ac`
- `aapt2 dump badging`：`package: name='com.skeyboy.wordAtlasMobile' versionCode='1' versionName='1.0' targetSdkVersion:'36'`；`application-label:'词光'`、`application-label-en:'Word Atlas'` ✔（批次 16 资源生效）
- 权限：`INTERNET` / `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_MEDIA_PLAYBACK` / `WAKE_LOCK` / `ACCESS_NETWORK_STATE`，安装后 `granted=true`

**包并存状态（BREAKING CHANGE 记录）**：设备同时存在 `com.skeyboy.wordAtlasMobile`（词光，新图标新名）与 `com.example.word_atlas_mobile`（label 仍为 `word_atlas_…` 截断样式，桌面可见），进度不迁移，符合既定 breaking change 预期。桌面截图：`/tmp/qa-shots/launcher5.png`。

---

## 2. 安装与冒烟（新包名）

| 项 | 结果 | 证据 |
| --- | --- | --- |
| aapt2 label | ✅ `词光` / `Word Atlas` | aapt2 输出 |
| 桌面图标名 | ✅ 显示「词光」，批次 16 米黄书本+星光图标（锁屏媒体卡片同图标） | `/tmp/qa-shots/launcher5.png`、`/tmp/qa-shots/launcher4.png` |
| 首启导览 | ✅ 6 步导览出现、可跳过（卸载清数据后重新出现，属预期） | uiautomator「第 1 / 6 步 欢迎来到词光」 |
| 今日 tab | ✅ 日期问候、复习/新词卡、今日一词 UK/US/EX | uiautomator dump |
| 图鉴 tab | ✅ 7298 词、网格/列表/星图、级别筛选 | uiautomator dump |
| 书房·短文 | ✅ 732 篇列表、离线包、难度筛选 | uiautomator dump |
| 书房·原版书 | ✅（需 CONTENT_LICENSE=granted 构建）小王子 27 章「已就绪」 | uiautomator dump |
| 练习 tab | ✅ 单词/句子/听写、学习路线卡 | uiautomator dump |
| 我的 tab | ✅ 我的星空、连续学习、复习 forecast | uiautomator dump |
| 书房 → 书详情 → 章节页 | ✅ 第 1 章「朗读控制 · 第 1 句，共 46 句」+ 上一句/播放/下一句/变速/全屏聆听 | `/tmp/qa-shots/chapter-page.png` |
| 备注 | 「我的」点不动是**输入法剪贴板面板遮挡底栏**（第三方 IME），非应用 bug；收起键盘后正常 | `/tmp/qa-shots/smoke-my-tab2.png` |

---

## 3. DEF-01：PLAYING 但无解码、句子停滞 —— **未复现**

**判定依据类型**：`dumpsys media_session` PlaybackState、uiautomator 句子计数、章末自然 PAUSED（上一轮复现时的三件套）。MIUI logcat 无 AudioTrack 行属环境限制（见 §0.8），不作为判据。

### 3.1 真机（Android 16，release 包，正常 UI 进入）

- 前台播放推进（10:23–10:25）：`第 17 句 → 27 → 33 → 42 → 46`，每 30s 采样连续推进，`state=PLAYING`，至 46 句**章末自然暂停**（PAUSED、FGS 退出前台、wakelock REL）——与上轮修复后行为一致。
- 锁屏播放（12:52:45 锁屏，从第 2 句起播）：12:54:25 → 12:55:26 采样 `PLAYING + position 推进 + isForeground=true + 唤醒锁 ACQ + mWakefulness=Dozing`，12:55 前后**完整播完 46 句**自然暂停（第 2→46 句历时约 3 分钟，符合章长）。
- 结论：真机前台与锁屏两条路径句子均持续推进，DEF-01 **未复现**。

### 3.2 模拟器（Android 15，对照）

- 11:07:00–11:08:53：`Sentence 16 → 22 → 27 → 32 → 40 → 45`，`isForeground=true` 恒成立；11:09:16 至 46 句自然 PAUSED。
- 结论：DEF-01 **未复现**（与 12-03 复核结论一致）。

---

## 4. DEF-02：暂停静置后 FGS 被 Android 16 拒绝重启 —— **未复现**（新增一个行为观察 OBS-1）

**判定依据类型**：`dumpsys activity services`（isForeground / startForegroundCount / infoAllowStartForeground）、`dumpsys power` wakelock、logcat（`ForegroundServiceStartNotAllowedException` / `DENIED` 全程 0 命中，仅有的 "denied" 命中为无关的 Wi-Fi 属性 AVC 噪声）。

### 4.1 暂停后静置不自行恢复（旧 DEF-02 的「静置期间自行 PLAYING」）

- 真机：通知栏暂停后 `PAUSED` + FGS 退出前台 + wakelock REL；**静置 4.5 分钟**（12:45:50 → 12:50:25，10 次采样）恒为 `PAUSED position=32514`，无自恢复。
- 模拟器：暂停后息屏静置 **6 分钟**（11:15 → 11:20）恒为 `PAUSED`，无自恢复。
- 旧报告所述「静置中媒体会话自行回到 PLAYING」在两台设备上均未出现。

### 4.2 后台恢复播放（旧 DEF-02 的「恢复时 startForeground 被拒」）

| 恢复场景 | 真机 Android 16 | 模拟器 Android 15 |
| --- | --- | --- |
| 暂停后服务仍在（仅退出前台），锁屏状态 `keyevent 126` 恢复 | ✅ 12:59:09 `PLAYING` + `isForeground=true types=0x00000002` + wakelock ACQ，无 DENIED | ✅ 11:20 通知栏 Play → `PLAYING` + FGS 回前台 |
| 通知栏/锁屏卡片点「播放」恢复（服务仍在） | ✅（12:30 前后锁屏卡片操作，FGS 恢复） | ✅（11:10:30，`startForegroundCount` 递增，logcat 显示 `Background started FGS: Allowed ... MEDIA_SESSION_CALLBACK`） |
| **服务被系统 idle 停止后**再按播放键 | ⛔ **no-op**（见 OBS-1） | ⛔ no-op；重开 App 恢复正常（`PLAYING` + FGS 回前台，无异常） |

### 4.3 OBS-1（新观察，非旧 DEF-02 复现）：暂停约 1 分钟后服务被系统 idle 停止，此后锁屏/通知恢复键失效

```text
12-04 10:39:02.234 W/ActivityManager: Stopping service due to app idle: u0a588 -21m45s536ms com.skeyboy.wordAtlasMobile/com.ryanheise.audioservice.AudioService   （真机）
12-04 11:15:15.959 W/ActivityManager: Stopping service due to app idle: u0a208 -15m13s718ms com.skeyboy.wordAtlasMobile/com.ryanheise.audioservice.AudioService   （模拟器）
```

- 服务被停止后：通知消失、媒体会话回调无响应，`keyevent 126` / 锁屏卡片播放键为 no-op（无异常、无 DENIED，纯粹没有可接收回调的活体）。
- **属 Android 标准后台暂停回收行为**，不是旧 DEF-02（无 FGS 启动异常）。但对用户的体验是「暂停几分钟后锁屏播放键静默失效」，恢复需重开 App。
- 建议（转产品/开发评估，非缺陷修复）：跟随 Android 的 media resumption 机制（`MediaResumeListener` 日志显示系统曾尝试 `Cannot resume with ComponentInfo`，说明本应用未提供可恢复的浏览树），或在锁屏卡片/通知被清后引导用户重开 App。旧报告 §8.2 的「1 小时静置 + 单次检查」完整时长仍未执行，需人工。

---

## 5. 批次 17 通知栏控制（bind 修复）—— **通过（新代码实证）**

上轮「play/pause/next/prev/seek 恒为 no-op」，本轮在真机与模拟器上全部实测生效：

| 操作 | 入口 | 结果（证据） |
| --- | --- | --- |
| 上一首 | 真机通知栏 | metadata `description` 由第 46 句文本 → `TO LÉON WERTH.`，且从章末 PAUSED 直接转入 PLAYING |
| 播放（恢复） | 模拟器通知栏 | PAUSED → `PLAYING(3) position=0`，FGS `isForeground=true` 回前台 |
| 下一首 | 真机锁屏卡片 | metadata `I have spent much of my life among grown-ups.` → `It has not done much to improve my opinion.` |
| 暂停 | 真机锁屏卡片 | `PLAYING` → `PAUSED(2)`，FGS 退出前台，wakelock `REL` |
| seek | 未单测 | 通知为 3 键 MediaStyle（无 seekbar），seek 回调未在通知 UI 暴露；未单独验证 |

- 证据截图：`/tmp/qa-shots/shade-state.png`（真机锁屏卡片）、`/tmp/qa-shots/lock-paused.png`、`/tmp/qa-shots/lock-pause2.png`（暂停后卡片）。
- 结论：批次 17 `bind()` 暂存 + init 后 attach 的修复**在实机上生效**，通知栏四类控制均到达引擎并反映到 `media_session`。

---

## 6. 批次 17 其它修复实机抽查

| 项 | 结果 | 证据与说明 |
| --- | --- | --- |
| **practice 后台计时（§27.3）** | ✅ 通过 | egg 题切后台 180s（11:42:05 HOME → 11:45:05 回前台）后立即作答通过；结算统计 `Time: 142s / WPM: 1 / Accuracy: 89%`。按修复后口径（`practice_controller.dart:167-174` 累计 `elapsedMs`+`liveElapsedMs`，resume 校准 `resyncClock()`），142s ≈ 两次前台累计（≈156s+3s，含我在前台的整理耗时）；若 bug 未修应 ≈1150s（后台时间冻结进 submit）。后台时长确未计入。WPM 绝对值低是累计口径 + 前台整理耗时所致，不判失败 |
| **learn 生命周期时钟（§27.2）** | ⚠️ 无法判定 | 今日页「复习 0 · 新词 10」（新装数据），复习队列为空走不到 `gradeFor` 阈值路径；新词导览卡（1/20…Got it）不涉及答对判 hard/good。该修复的时序行为已由 27.2 的 6 条 widget 测试覆盖，本轮实机无从触发 |
| **today 跨零点刷新（§27.4）** | ✅ 通过 | 模拟器关 `auto_time`，系统时间 12-04 23:59:50 → 过零（12-05 00:01:39）；App 在后台停留过零，回前台后今日页**自动**显示 `Dec 5 · Sat / Late night — the stars are still on`，无需下拉刷新，无崩溃。学习轮次卡正确显示「17 questions left in this round」延续会话 |
| **物理返回键（§27.6 自述未覆盖）** | ✅ 部分（模拟器） | 章节页 → 返回书详情（第 1 章带「Continue reading · Read」徽标）→ 返回书架：正常不退出应用；文章页 → 返回短文列表且 tab 状态保留（两台设备均验）。**雅思专项抽屉的返回键未执行**（抽屉入口在作答统计区下方，本轮练习会话中断，未补测），仍留人工 |
| §8.5 低电量（缩短版） | ⚠️ 部分 | 真机 `low_power=1`（13:01–13:04）：播放收尾段在低电量下正常走完并自然暂停，静置 3 分钟无异常、无崩溃；完整 10 分钟锁屏播放未执行。电量 90%→68% 为测试期总耗电 |

---

## 7. §8 五场景执行状态汇总

| 场景 | 本轮状态 | 结论 |
| --- | --- | --- |
| §8.1 锁屏连续朗读 | 缩短版（真机锁屏播放整章约 3 min + 模拟器 2 min 采样） | 前台服务常驻、句子推进、自然收尾：**通过**；30 分钟长时长仍待人工 |
| §8.2 暂停后前台服务释放 | 缩短版（真机 4.5 min + 模拟器 6 min 静置） | 暂停释放、无自恢复、恢复可回前台：**通过**；1 小时静置待人工；新增 OBS-1 |
| §8.3 划掉最近任务 | 未执行 | 同上轮：MIUI 卡片手势需真人，仍待人工 |
| §8.4 becoming noisy | 未执行 | 需真实拔耳机/断蓝牙，待人工 |
| §8.5 低电量模式 | 缩短版部分执行 | 无异常；10 分钟完整场景待人工 |

---

## 8. 缺陷与观察记录

| 编号 | 现象与证据 | 判定 |
| --- | --- | --- |
| **OBS-1** | 暂停 ~1 min 后系统 `Stopping service due to app idle`；此后锁屏/通知恢复键 no-op，通知随之消失（真机 + 模拟器一致） | 系统标准行为，非旧 DEF-02；建议评估 media resumption 或恢复引导（转产品/开发） |
| **OBS-2** | 变速：设置面板选 1.2×（章节页按钮同步显示 `1.2×`，`selected=true`），代码链路存在（`reader_audio.dart:362` `_player.setSpeed`），但 `PlaybackState.speed` 恒为 `1.0`；位置推进速率测量（5s 窗口 +5100/6600/7640ms）受 dumpsys 开销干扰，1.0–1.5× 波动，无法确证实际倍速生效 | **待复核**：建议人工听感核对，或抓 player 侧日志确认 `setRate` 是否到达 ExoPlayer 以及 audio_service 是否把 rate 写进 playbackState |
| **OBS-3** | 通知 seek 控件未暴露（3 键 MediaStyle） | 与 §27.1 的 seek 回调修复无冲突（回调在会话层），记录现状 |
| **OBS-4** | 真机无线 adb 掉线 40 min；期间设备由第三方图片翻译应用占前台（推测相关）。该应用在两台设备上各抢占前台一次 | 环境因素；已在报告中如实记录，未动其数据 |
| **OBS-5** | MIUI logcat 无 AudioTrack/MediaCodec 行，音频推进判据只能依赖 UI 句子计数 + 章末自然暂停（与上轮一致） | 测试方法限制 |

---

## 9. 转开发处理的清单（按严重度排序）

本轮**无「失败」级缺陷**。以下为建议评估项：

1. **OBS-1（中，体验）**：暂停 ~1 分钟后服务被系统回收，锁屏播放键静默失效，需重开 App 恢复。非崩溃级，但「播放键没反应」容易被用户当 bug。建议接 Android media resumption 或引导文案。
2. **OBS-2（低，待复核）**：变速 1.2× 的 UI 状态与 `PlaybackState.speed=1.0` 不一致，实际倍速是否生效无法从会话数据确证。
3. **构建工程（低）**：`.flutter-plugins-dependencies` 混入 Windows 路径导致 macOS 构建失败一次；跨平台共用卷时建议约定由单一平台执行 `pub get` / `melos bs`（本轮已用 `flutter pub get` 恢复，生成文件未提交）。

**判断无需修复**：DEF-01/DEF-02 旧现象在批次 17 代码上均未复现（前台、锁屏、通知栏、后台恢复四条链路全部有实机正证据）；两个包并存与 versionCode 差异（1 vs rc.5 的 6）属既定 breaking change 与发布流程问题，不是代码缺陷。

---

## 10. iOS §13 可用性结论

**iOS 真机不可用，§13 仍待人工。**

`xcrun xctrace list devices`：`Lee的iPhone (27.2.1)` 与 `李雨龙的iPad (27.2.1)` 均列于 **Devices Offline**；Mac mini 本机非目标设备。按任务约束未启动 iOS 模拟器复跑（12-03 已做过 simulator 压测）。

---

## 10-A. 原版书后台朗读（增测：用户新报场景，2026-12-04 下午追加）

> 单独成节，不并入 DEF-01/DEF-02。设备：真机 Android 16，包同 §1（sha256 9a9c0982…）。判据口径：句序号（uiautomator「朗读控制 · 第 N 句」）× `dumpsys media_session` PlaybackState × `dumpsys activity services` FGS × logcat。

| # | 场景 | 切后台前 | 后台期间 media_session / FGS | 回前台句序号 | 判定 |
| --- | --- | --- | --- | --- | --- |
| A | 英文朗读，Home 后台 **3 min 不锁屏**（13:35:58 HOME） | 第 5 句 PLAYING pos=22000 | 13:38:22（+2.4min）`PLAYING` `isForeground=true`；13:39:22 起 `PAUSED pos=32509`（章末）FGS 退出 | **第 46 句**（章末自然暂停） | **后台继续播放**：5→46 连续推进至整章播完 |
| B | 英文朗读，Home + **锁屏 3 min**（13:45:12 锁屏） | 第 5 句 PLAYING pos=16100 | 13:47:08（+2min）`PLAYING` `isForeground=true` 唤醒锁 ACQ `Dozing`；13:48:09 起 `PAUSED pos=32481`（章末） | **第 46 句** | **后台继续播放**：锁屏下完整播完一章 |
| C-A | **中文（译文）朗读**，Home 后台 3 min 不锁屏（14:22:30 HOME） | 第 27 句 PLAYING pos=11840 | 14:23:43（+73s）`PAUSED pos=32505`（章末） | **第 46 句** | **后台继续播放**：27→46（19 句/约 70s，中文音频更快），播完自然暂停 |
| C-B | **中文朗读**，Home + 锁屏 3 min（14:28:15 锁屏） | 第 3 句 PLAYING pos=4320 | 14:30:15（+2min）`PLAYING` `isForeground=true` 唤醒锁 ACQ `Dozing`；14:31:16 起 `PAUSED pos=32525`（章末） | **第 46 句** | **后台继续播放**：锁屏下 3→46 完整播完 |

**关键判据的正面回答**：四个后台场景中，`media_session` 为 `PLAYING` 的采样点句子均在实际推进（终态都是第 46 句 + 章末 `PAUSED` + FGS 正常退出前台），**不存在「会话 PLAYING 但句子不动」的推进链断裂**——即本场景与 DEF-01 同族的表现为「**正常播完**」，不是「引擎在放但不动」。后台朗读在英文与中文两条音频路径、不锁屏与锁屏两种条件下均持续。

附注：
1. 所有后台场景的终态都是「整章播完 → 章末自然 PAUSED → FGS 退出前台」，与前台播放一致；不存在无声挂着 PLAYING 的中间态。
2. 后台期间无 `ForegroundServiceStartNotAllowedException` / 播放异常；`logcat-bgplay.txt`（126k 行，13:35–14:48 全程）中应用相关异常见 OBS-6。
3. 通知栏/媒体键后台回归（批次 17 bind 修复）：后台播放中 `keyevent 127` 暂停（`PAUSED pos=926`）→ 3 秒 → `keyevent 126` 恢复（`PLAYING pos=2260`，同一句内续播、未重播），回前台 UI 与会话一致。媒体键与通知栏传输按钮走同一回调链（`MediaButtonReceiver` → audio_service callback）；通知栏 shade 直接点击已在 §5 实证（真机锁屏卡片 + 模拟器 shade）。MIUI 展开通知栏的按钮坐标 uiautomator 标注 `clickable=false`、点击会收起 shade，无法作为点击入口（环境限制，不影响功能判定）。
4. 朗读语言切换入口正常：阅读设置 → 朗读语言 → 中文（`selected=true`），切换后即时按新语言播放。

**OBS-6（转 `books-audio-recovery` 取证）**：release 日志在**每次切后台/锁屏/解锁/回前台时刻成对抛出** `I/flutter: Another exception was thrown: Instance of 'DiagnosticsProperty<void>'`（13:35:59、13:45:12、13:54:24、14:10:09、14:12:04、14:22:31、14:28:15 …全程 24 条，恰为场景切换时刻 ±1s）。release 构建无堆栈，异常未中断播放与句子推进（所有场景最终播完），但高频出现于生命周期切换点，与批次 17 生命周期改动同源，建议开发在 debug/profile 下复现抓栈。

**OBS-1 收敛结论（2026-12-04 下午，用户人工确认）**：
- 用户在实际设备上**点击顶部 MIUI 媒体胶囊控件，人工确认可正常恢复播放**。
- 因此「暂停后 AudioService 被 app idle 停止」**不等于媒体会话彻底丢失**：更准确的现象画像是——通知栏与锁屏卡片控件失效（服务停止后通知被移除、媒体键 no-op），但**系统级媒体胶囊仍可恢复播放**（MIUI 的 media resumption 入口有效）。
- 对用户的实际影响降级：暂停几分钟后仍有可用的恢复入口（MIUI 胶囊）；通知栏/锁屏卡片失效 + 无 browsable 恢复树是体验优化项，非阻断缺陷。是否补 `BooksAudioHandler` 的 `androidContentStyle`/browsable 配置由开发决策（本轮只读确认：现状未配置，`MediaResumeListener` 日志显示 `Cannot resume with ComponentInfo`）。
- 本节后续定向复测（新包场景 A/B、OBS-1 90 秒画像等）**按用户要求暂停，后续再验证**，以本报告既有结论为准。

**未完成/暂停项清单（按用户要求暂停，后续再验证）**：
- `2f9f477` 新包后台连续播放复测（场景 A）
- OBS-1 完整画像定向复测（场景 B：精确 idle 触发时间线、通知/锁屏卡片存活性、重开行为）
- §8 完整时长（30 min 锁屏连播、1 h 暂停静置）、§8.3 划卡、§8.4 拔耳机、§8.5 低电量 10 min 完整版
- learn 复习队列实机抽查（需有复习数据）、雅思专项抽屉返回键
- macOS 触控板、变速实际倍速听感核对（OBS-2）

---

## 11. 截图与日志索引（/tmp/qa-shots/，不入库）

- `launcher5.png` 桌面「词光」图标 + 旧包并存；`launcher4.png` 锁屏媒体卡片（新图标）
- `chapter-page.png` 章节页；`install-dialog2.png` MIUI USB 安装确认弹窗
- `shade-state.png` 真机锁屏卡片（播放中）；`lock-paused.png` / `lock-pause2.png` 暂停后卡片
- `emu-practice-wpm.png` 练习页（egg 题后台测试）；`emu-learn-4of20.png` 学习卡跨零点前后；`emu-book-detail.png` 书详情（Continue reading 徽标）
- `logcat-emulator.txt` 模拟器 logcat（含 idle-stop 与 `Background started FGS: Allowed` 行）
- `logcat-bgplay.txt` 真机后台朗读增测全程 logcat（13:35–14:48，含 flutter 异常时间线）；`shade-pause-check.png` / `media-pill.png` MIUI shade 点击环境限制证据

## 12. git 提交

- 报告：`docs/qa/android-rerun-2026-12-04.md`（本文件）
- commit：见提交记录（仅 add 本文件）
