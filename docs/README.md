# Word Atlas Plus 文档

## 文档索引

- [architecture.md](architecture.md)：项目定位、分层与依赖图、各包职责、宿主路由/DI 聚合、feature_me 独立运行、数据流与技术选型落点。
- [configuration.md](configuration.md)：FVM/SDK 版本、Melos 脚本、代码生成命令与版本锁定、`AppSettings` 全部开关、FSRS 参数、API 与数据源说明。

## 快速上手

以下命令均在仓库根目录执行。项目固定 Flutter 3.47.8 / Dart 3.13.7（`.fvmrc`），`melos.yaml` 脚本已内置绝对路径 `/Users/lee/fvm/versions/3.47.8/bin/{flutter,dart}`；本环境 `fvm` 包装命令不可用，不需要配置 PATH。换机器时把 `melos.yaml` 中 flutter / dart 的绝对路径改为对应缓存目录即可。

```bash
melos run bootstrap        # = 绝对路径 flutter pub get + melos run generate
```

单独生成代码 / 分析 / 测试：

```bash
melos run generate         # 全包 build_runner，再对 localization 跑 dart run slang
melos run analyze          # dart analyze
melos run test             # dart test
```

运行与构建：

```bash
# 移动端：在 apps/mobile 下
/Users/lee/fvm/versions/3.47.8/bin/flutter run
melos run build:mobile     # 打 Android release APK

# 桌面端：在 apps/desktop 下
/Users/lee/fvm/versions/3.47.8/bin/flutter run -d macos
melos run build:desktop    # 打 macOS debug App（规避 release AOT 工具链问题）

# 「我的」模块独立运行
melos run run:me
# 或：cd packages/feature_me && /Users/lee/fvm/versions/3.47.8/bin/flutter run -t lib/main_standalone.dart
```

只跑核心算法测试：

```bash
cd packages/core && /Users/lee/fvm/versions/3.47.8/bin/flutter test
```

## 注意事项

- 不要直接用系统 `flutter`（3.41.4 / Dart 3.11.1），也不要用本环境不可用的 `fvm` 包装命令；统一用绝对路径 `/Users/lee/fvm/versions/3.47.8/bin/{flutter,dart}`。版本细节见 [configuration.md](configuration.md#sdk-与版本)。
- 代码生成有两类：`build_runner`（freezed / retrofit / injectable / riverpod / auto_route）与 slang CLI（`dart run slang`），不要混用。
- `*.freezed.dart`、`*.g.dart`、`router.gr.dart`、`di*.config.dart`、`strings.g.dart` 都是生成文件，不要手改。
- 已知环境限制（2026-12-01）：macOS debug 构建正常；release AOT 受 Flutter 3.47.8 + Xcode 27 工具链影响失败（属环境问题而非代码问题），因此 `build:desktop` 脚本使用 `--debug`。
