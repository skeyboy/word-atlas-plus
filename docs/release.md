# Release 发布流程

GitHub Actions 工作流：[`.github/workflows/release.yml`](../.github/workflows/release.yml)。

## 触发方式

1. **推荐：推送 tag**

   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```

   tag 必须形如 `v<主版本>.<次版本>.<补丁>`（可带 `+build` 后缀）。tag 里带连字符后缀（如 `v1.0.0-rc.1`、`v1.0.0-beta.2`）时，Release 会自动标记为**预发布**，不会成为 Latest 正式版；这是验证流水线的推荐方式。

   ```bash
   git tag v1.0.0-rc.1
   git push origin v1.0.0-rc.1   # 预发布
   git tag v1.0.0
   git push origin v1.0.0        # 正式版
   ```

2. **手动触发**：在 GitHub 仓库 Actions 页面选择 `Release` → `Run workflow`，填写版本号（不含 `v`）、构建号（留 `auto` 使用 run number）与是否预发布。

两种方式都会在 Release 中生成：

- 自动归类的发布说明：**本版新增内容**（`feat`）、**问题修复**（`fix`）、**其他变更**（其余 Conventional Commits）。
- 三平台产物与 `SHA256SUMS.txt`。
- 构建模式与签名说明（来自各平台写入的 `.meta` 文件）。

## 产物矩阵

| 平台 | Runner | 构建命令 | 附件 |
| --- | --- | --- | --- |
| Windows | `windows-latest` | `flutter build windows --release --build-name <版本> --build-number <构建号>` | `word-atlas-windows-<版本>-setup.exe`（Inno Setup 安装包） |
| macOS | `macos-latest` | `FLUTTER_XCODE_ARCHS=x86_64\|arm64 flutter build macos --release …`（同一 job 跑两遍） | `word-atlas-macos-<版本>-x64.dmg`、`word-atlas-macos-<版本>-arm64.dmg` |
| Android | `ubuntu-latest` | `flutter build apk --release --build-name <版本> --build-number <构建号>` | `word-atlas-android-<版本>.apk` |

### Windows：Inno Setup 安装包

脚本在 [`apps/desktop/windows/installer/word_atlas.iss`](../apps/desktop/windows/installer/word_atlas.iss)，CI 通过 `ISCC.exe` 编译，三条产品要求都写在脚本里：

| 要求 | 实现 |
| --- | --- |
| 安装引导默认中文 | `[Languages]` 只声明简体中文（仓库携带 `apps/desktop/windows/installer/ChineseSimplified.isl`），`ShowLanguageDialog=no` |
| 可更改安装目录 | 不设置 `DisableDirPage`，保留「选择安装位置」页 |
| 默认创建桌面快捷方式 | `[Tasks] desktopicon` 用 `Flags: checkedonce`，默认勾选、可取消 |

补充约定：

- 安装包内含 Flutter 的整个 `runner/Release` 目录（exe、DLL、`data\`），是真正的安装器而不是自解压压缩包。
- `AppId` 为固定 GUID，装过旧版本时走升级路径而不是并排装第二份。
- 非管理员用户可在提权对话框里改为「仅为我安装」，安装目录随之落到 `%LOCALAPPDATA%\Programs`。
- Inno Setup 用 6 优先、7 兜底（6 对商业使用免费，7 的编译器声明 Non-commercial use only）。**中文词条随仓库携带**：`apps/desktop/windows/installer/ChineseSimplified.isl`（6.5.0+ 格式；Inno Setup 6.3+ 支持无 BOM 的 UTF-8 .iss/.isl），CI 通过 `/DLangFile=` 传绝对路径，与 runner 是否自带语言文件解耦。
- **不要退回 `choco upgrade` 找语言文件**：实测 windows-latest 预装的 Inno Setup 6.7.x 的 `Languages` 目录只有 29 种语言、不含简体中文，而 Chocolatey 的 `innosetup` 最新只到 6.7.1，upgrade 是空操作。rc.6 / rc.7 的 Windows job 就是在 `Install Inno Setup` 步骤因此抛错；找不到仓库内语言文件时直接失败，不退化成英文向导。

### macOS：x64 与 arm64 两个 dmg

Flutter 的 release 构建默认产 universal 二进制；这里用 `FLUTTER_XCODE_ARCHS` 收敛到单一架构（Flutter 会把 `FLUTTER_XCODE_` 前缀的环境变量透传给 `xcodebuild`，且 release 时工具自身不传 `ARCHS`）。两个架构各构建一次、各自出 dmg，dmg 内除 app 还放了 `/Applications` 软链，拖入即安装。

标签不作数：流水线会用 `lipo -archs` 读主二进制的真实切片，`arm64` 包里只要还带 `x86_64` 切片就判定失败，避免把「通用包」冒充成单独 arm 包。

### Release 兜底规则

桌面 release AOT 在历史环境中曾受 Flutter 3.47.8 + Xcode 27 工具链影响失败（见 `docs/README.md`）。流水线策略：

1. 先尝试 `--release`；
2. 失败则自动重试 `--debug`，附件名追加 `-debug-fallback`；
3. 发布说明的「构建与签名说明」表会显式标记 `debug-fallback`，不会把兜底包冒充 release 包。

macOS 的 debug 兜底只在宿主架构与目标架构一致时可用（debug 的 `-destination` 被 Flutter 固定为宿主架构），交叉架构失败会直接报错而不是产出错标包。

Android 始终使用 `--release`，不走 debug 兜底。

## 签名与安全说明

| 平台 | 当前状态 |
| --- | --- |
| Windows | 安装包与可执行文件均未做代码签名，首次运行会触发 SmartScreen「更多信息 → 仍要运行」 |
| macOS | 未做 Apple 签名 / 公证，dmg 打开后首次运行需右键 → 打开（或 `xattr -dr com.apple.quarantine`） |
| Android | 未配置 secrets 时使用工程现有 debug 签名配置，仅供内测；配置下列 secrets 后自动切换为 release 签名 |

> Inno Setup 版本选择：流水线优先用 6（对商业使用免费），找不到才用 7。Inno Setup 7 的编译器声明 “Non-commercial use only”，若本项目将来商用，请在 Windows runner 上固定使用 Inno Setup 6.x。中文语言文件随仓库携带，6.7.4 / 7.1.1 均已实测可编译。

Android release 签名需在仓库 Settings → Secrets and variables → Actions 中配置：

| Secret | 说明 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | JKS/keystore 文件的 base64 文本（`base64 -w0 release.jks`） |
| `ANDROID_STORE_PASSWORD` | keystore 密码 |
| `ANDROID_KEY_ALIAS` | key alias |
| `ANDROID_KEY_PASSWORD` | key 密码 |

四个 secret 必须同时提供，否则流水线保持 debug 签名并输出 warning。keystore 与 `key.properties` 均被 `.gitignore` 排除，不会进仓库。Gradle 侧通过 `apps/mobile/android/app/build.gradle.kts` 中的条件分支读取 `apps/mobile/android/key.properties`。

## 门禁与校验

发布前 `verify` job 会执行：

1. `flutter pub get`
2. `dart run slang`（localization）
3. `dart run build_runner build --delete-conflicting-outputs`（各包）
4. `flutter analyze --no-pub`
5. 14 个测试目录逐包 `flutter test --no-pub`

任一失败，三个构建 job 与 Release job 都不会执行。生成文件不入库，每次 runner 都按 `docs/configuration.md` 的顺序重建。

发布流水线自身也有轻量 CI：`.github/workflows/ci.yml` 在 push `main` / PR 时运行 `scripts/test_release_notes.py`（8 条端到端测试，覆盖 feat/fix 归类、上一 tag 排除、附件表与 SHA256），并校验 `release.yml` / `ci.yml` / `wa-bootstrap/action.yml` 的 YAML 结构与关键字段，防止配置漂移。

产物校验：发布说明列出每个附件的 SHA256；下载后执行：

```bash
sha256sum -c SHA256SUMS.txt
```

## 发布说明文字来源

- **自动部分**：`scripts/release_notes.py` 读取上一版本 tag 到当前 HEAD 的 commit，按前缀归类并展开提交正文。
- **人工汇总部分**：仓库根目录 [`CHANGELOG.md`](../CHANGELOG.md) 记录每个版本「新增了什么 / 修复了什么」的可读摘要。
- 工作流会把发布说明前 40 行写入 GitHub Actions 的 Step summary，便于在日志中直接核对本版内容与修复项。

## 应用内更新

设置页「检查更新」与每天首次启动各自触发检测：

- 数据源为 GitHub Releases API（`/releases`，可识别 rc 预发布），资产 SHA256 优先取 `digest`，缺失时从同发布 `SHA256SUMS.txt` 回填；下载完成后再次校验，坏包立即删除。
- 版本比较使用 `pub_semver`，忽略 build metadata；当前版本为 rc 时才纳入预发布，正式用户不会被推向 rc 包。
- 每日检测只写设备本地 `shared_preferences`（`word-atlas:update:last-check` / `...:skipped-version`），不进备份、不跨设备迁移；「忽略此版本」仅对自动检测生效。
- 平台动作由宿主实现：`feature_me` 只做检测、弹框与下载；PC/mobile 各自注册 `UpdateInstaller`/`UpdatePlatform`。
  - Windows：Inno Setup `/VERYSILENT /NORESTART /CLOSEAPPLICATIONS`，UAC 不可绕过，完成后提示重启。
  - macOS：不自动挂载/复制未签名 dmg，打开 Finder 后由用户右键打开并拖入 Applications（Gatekeeper）。
  - Android：`REQUEST_INSTALL_PACKAGES` 是特殊权限，先检查/引导「安装未知应用」，再通过 `FileProvider` content URI 交给系统安装器。无权限时原生把待装包路径写入 `word_atlas_update` 偏好并跳设置页，用户授权返回前台后由 `onResume` 续装（30 分钟内有效），不需要用户重新走一遍更新流程；进程被回收时也能在下次启动 `onResume` 补完。
  - Android 后台下载约定：APK 由系统 `DownloadManager` 下载到应用专属目录，切后台 / 进程被回收都不中断；同 URL 的活动任务会被原生复用，sha256 校验失败立即删包、不交给安装器。重复点击与前台 / 后台进度门禁见 `docs/verification.md` §30.2–30.5。
  - iOS：不能自行安装 IPA，只打开发布页 / App Store 引导。
- 更新弹框正文使用可滚动 `SingleChildScrollView` + `ConstrainedBox(maxHeight)`，长 release notes 不会把操作按钮挤出屏幕；用户可选择更新、稍后或忽略版本。

### 更新包生命周期（持久化 / 复用 / 清理）

三平台统一由 `UpdateArtifactRegistry` 管理已下载安装包的元数据，满足「**重启后已下载的包依然有效，直到对应的版本确实装上才清理**」：

- **落盘位置**：桌面端与 iOS 由 `DioUpdateDownloader` 下载到持久目录 `<persistentRoot>/updates/`（桌面在用户根目录 `.word-atlas`，见 `docs/recovery-snapshot.md`；移动端在沙盒 Documents）；Android 由 `DownloadManager` 落到应用专属下载目录。下载走 `*.part` 分片 + 原子替换，校验失败只删分片，不破坏可能仍有效的旧包。
- **登记**：下载并校验通过后 `controller.install()` 调 `record(asset, version, path)`，把「资产名 → 目标版本 → 路径 → sha256」写入本地清单 `word-atlas:update:artifacts`（不进备份）。
- **复用**：再次更新时 `controller.install()` 先 `findReusable(asset, currentVersion)`——文件存在、sha256 匹配、且目标版本高于当前版本（`isUpdateInstalled` 判定）时直接用本地包，不重复下载。app 重启后清单与文件都还在，因此已下载的包跨重启有效。
- **清理**：每天首次检测拿到当前版本后，controller 调 `cleanupInstalled(currentVersion)`——仅删除「当前版本已不低于其目标版本」（= 对应版本已安装）的包并移除清单项；更高版本、尚未安装的包会保留。非法版本保守不清理。
- 清单损坏按空处理、单包 IO 失败不影响其它包与更新主流程；所有 registry 调用都在 controller 内 `try/catch` 隔离。
- 端到端验证：`flutter test scripts/verify_update_artifact_test.dart`，覆盖「下载 → 重启复用 → 安装后清理 → 未安装版本保留」。

## 已知边界

- 不发布 iOS 包（本次需求仅 Windows / macOS / Android）；iOS 端更新只做引导。
- 真机五场景压测、iOS GUI 自动化不在 CI 内，仍按 `docs/verification.md` 的人工流程执行。
- 主仓首次克隆需 `git clone --recurse-submodules`；CI 构建不依赖 `reference/word-atlas` 内容，但已保留 checkout full history 以便生成 release notes。
