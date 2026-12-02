# Android release 缺失 INTERNET 权限修复验证（2026-12-02）

## 1. 缺陷描述

- **现象**：release 包无法访问网络，Books / Reading / Atlas 的静态 JSON 与封面全部加载失败。
- **根因**：`apps/mobile/android/app/src/main/AndroidManifest.xml` 的 `<uses-permission>` 区块只有 `WAKE_LOCK` / `FOREGROUND_SERVICE` / `FOREGROUND_SERVICE_MEDIA_PLAYBACK`，**没有 `android.permission.INTERNET`**。debug 与 profile 各自的 `src/debug/AndroidManifest.xml`、`src/profile/AndroidManifest.xml` 虽有该权限，但二者不参与 release 构建，因此 release 合并 manifest 中缺失该权限。
- **影响面**：所有 release 安装包的联网数据加载；与 Dart 侧代码无关（本地静态资源读取亦受 Android 权限模型约束）。

## 2. 修复 diff

唯一代码改动位于 `apps/mobile/android/app/src/main/AndroidManifest.xml`，在 `<uses-permission>` 区块内补齐：

```diff
diff --git a/apps/mobile/android/app/src/main/AndroidManifest.xml b/apps/mobile/android/app/src/main/AndroidManifest.xml
@@ -1,6 +1,9 @@
 <manifest xmlns:android="http://schemas.android.com/apk/res/android">
     <!-- 书房后台朗读（audio_service 0.18.19）：插件自身 manifest 为空，
          以下权限 / 服务 / 接收器必须由宿主声明。 -->
+    <!-- release 包需联网读取 Books/Reading/Atlas 静态 JSON 与封面；
+         debug/profile 各有一份 INTERNET 声明，manifest merge 会去重。 -->
+    <uses-permission android:name="android.permission.INTERNET"/>
     <uses-permission android:name="android.permission.WAKE_LOCK"/>
     <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
     <!-- targetSdk >= 34 必须声明媒体播放类型的前台服务权限。 -->
```

**未删除** debug / profile 的重复声明：manifest merge 会去重，下方证据显示合并结果中 `INTERNET` 恰好出现 1 次。

## 3. 构建方法、命令与结果

仓库位于 UNC 共享盘（`\\Mac\PSSD\own\word-atlas-plus`，挂载为 `/w/own/word-atlas-plus`），Flutter Gradle 在该路径会报 `UNC path is missing hostname`，因此按 `docs/verification.md` §12.4 / `docs/configuration.md` 的做法，用本地 NTFS 干净快照构建。

### 3.1 快照与依赖准备

```bash
SNAP=/c/Users/lee/AppData/Local/Temp/wa-release-internet-2026-12-02
mkdir -p "$SNAP"
git -C /w/own/word-atlas-plus archive HEAD | tar -x -C "$SNAP"

# 复制 35 个 gitignored 生成文件（*.g.dart / *.freezed.dart / *.config.dart 等）
# 候选来源：git -C /w/own/word-atlas-plus ls-files --others --ignored --exclude-standard
# 同时把本轮修改后的主 manifest 复制进快照（HEAD 不含本轮改动）

cd "$SNAP"
flutter pub get --offline          # Changed 180 dependencies!，退出码 0
flutter analyze --no-pub           # No issues found! (61.9s)，退出码 0
```

生成文件已齐全且 analyze 通过，故**未执行** `dart run slang` / `dart run build_runner build`。

### 3.2 release 构建

```bash
cd "$SNAP/apps/mobile"
flutter build apk --release --no-pub
```

| 项 | 结果 |
| --- | --- |
| 构建结果 | **成功**（退出码 0） |
| 起止时间 | 2026-12-02 20:52:11 +0800 → 20:57:17 +0800 |
| 耗时 | **306 秒**（约 5 分 6 秒；Gradle `assembleRelease` 299.8s） |
| APK 绝对路径 | `C:\Users\lee\AppData\Local\Temp\wa-release-internet-2026-12-02\apps\mobile\build\app\outputs\flutter-apk\app-release.apk` |
| APK 大小 | **62,647,856 字节（59.7 MB）** |
| 包信息 | `com.example.word_atlas_mobile`，versionCode `1`，versionName `1.0`，target/compileSdk 36 |

日志摘要（无错误）：

```text
Running Gradle task 'assembleRelease'...
WARNING: plugins applying Kotlin Gradle Plugin (KGP): share_plus   # 既有警告，与本次修复无关
Warning: SDK processing. ... SDK XML version 4 vs up to 3          # 既有警告
Font asset "MaterialIcons-Regular.otf" was tree-shaken ... (99.2% reduction)
Running Gradle task 'assembleRelease'...                          299.8s
√ Built build\app\outputs\flutter-apk\app-release.apk (59.7MB)
```

## 4. manifest 证据

### 4.1 `aapt dump badging`（APK 本体）

工具：`C:\Users\lee\Documents\developments\android-sdk\build-tools\36.0.0\aapt.exe`（不在 PATH，使用绝对路径）。

```bash
aapt.exe dump badging <apk>
```

关键输出行：

```text
package: name='com.example.word_atlas_mobile' versionCode='1' versionName='1.0' platformBuildVersionName='16' platformBuildVersionCode='36' compileSdkVersion='36' compileSdkVersionCodename='16'
uses-permission: name='android.permission.INTERNET'          <-- 本次修复证据
uses-permission: name='android.permission.WAKE_LOCK'
uses-permission: name='android.permission.FOREGROUND_SERVICE'
uses-permission: name='android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK'
uses-permission: name='android.permission.ACCESS_NETWORK_STATE'
uses-permission: name='com.example.word_atlas_mobile.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION'
```

退出码 0；`INTERNET` 在 APK 中**恰好 1 条**。

### 4.2 构建中间产物（合并 / 打包 manifest）

- `apps/mobile/build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml`
- `apps/mobile/build/app/intermediates/packaged_manifests/release/processReleaseManifestForPackage/AndroidManifest.xml`

两份文件的权限清单一致，且 `grep -c 'android.permission.INTERNET'` 均为 **1**：

```text
18:    <uses-permission android:name="android.permission.INTERNET" />
19:    <uses-permission android:name="android.permission.WAKE_LOCK" />
20:    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
22:    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" />
38:    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />
44:    <uses-permission android:name="com.example.word_atlas_mobile.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" />
```

说明 debug/profile 的重复声明已被 manifest merge 去重，无需删除。

## 5. 压测入口说明

- 用户裁决：真机压测允许使用**临时 harness 直达章节页**，但必须事后删除，且**不新增正式导航**。
- 本轮交付遵守该边界：**未修改任何 Dart 源码**，未添加任何路由 / 导航入口，APK 内章节页仍走既有正式 UI 路径；未创建 harness。
- 后续若确需该入口，只能在一次性构建快照或临时副本中加入，压测结束后删除，不进入仓库、不作为产品功能交付。

## 6. 遗留项（未完成，不得记为通过）

- **`docs/verification.md` §8 Android 前台服务五场景真机压测仍待人工执行**：① 30 分钟锁屏连续朗读；② 暂停 1 小时后前台服务释放；③ 划掉最近任务；④ 耳机拔出（becoming noisy）；⑤ 低电量模式 / 省电模式。本次仅完成静态权限修复与 APK 构建/反编译核验，**未做任何真机压测**。
- 本次构建的 APK 是上述场景的前置条件（此前 release 包因缺 INTERNET 无法加载章节数据）；场景结果须在真机执行后另行记录，本报告中一律不标注通过。
- 未执行 git add / commit / 任何 git 写操作；改动仅在工作树中。

## 7. 本轮改动文件清单

| 文件 | 改动 | 是否入库 |
| --- | --- | --- |
| `apps/mobile/android/app/src/main/AndroidManifest.xml` | 补 `android.permission.INTERNET`（1 行 + 2 行注释） | 工作树已修改，未提交 |
| `docs/qa/android-release-internet-2026-12-02.md` | 新建本报告 | 未提交 |
| `C:\Users\lee\AppData\Local\Temp\wa-release-internet-2026-12-02\**` | 本地 NTFS 一次性构建快照（含生成文件副本与修复后 manifest） | 临时目录，非仓库 |

工作树中另有与本任务无关的改动（含 Dart 源码、多份文档与 `reference/`），非本轮产生，本任务未触碰；APK 快照取自 `git archive HEAD`，不包含这些未提交改动。
