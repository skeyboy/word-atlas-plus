# word-atlas-plus 项目长期笔记

## 项目定位
「词光 Word Atlas Plus」：基于开源词光（IELTS 7298 词、插画、英美发音、FSRS 间隔复习）的模块化跨平台 Flutter 重构。PC（macOS/Windows）与 mobile（iOS/Android）为两个独立宿主 app，业务 UI/逻辑全部在 package 中复用。

## 仓库结构
- `packages/core`：领域模型（freezed）、FSRS-6 调度器、端口抽象（纯 Dart）。
- `packages/network`：Retrofit 客户端 + 词库数据源（静态 JSON API）。
- `packages/storage`：shared_preferences 进度持久化 + 备份导入导出。
- `packages/localization`：slang 中英国际化。
- `packages/ui_kit`：主题 / 响应式布局 / 通用组件 / 共享 locator 与 Riverpod providers。
- `packages/feature_{today,atlas,learn,practice,galaxy,me}`：业务模块，均提供 @RoutePage 页面 + Riverpod controller；feature_me 可独立运行。
- `apps/mobile`、`apps/desktop`：两个宿主，各自聚合路由与 DI。

## 环境约定
- 使用 fvm Flutter 3.47.8（Dart 3.13.7），`.fvmrc` 已标记；调用 `/Users/lee/fvm/versions/3.47.8/bin/flutter`。
- 生成器版本锁定：build_runner 2.16.1 / freezed 4.0.1（analyzer 13.x 兼容）。
- slang 用 CLI：`dart run slang`；其余用 `dart run build_runner build`。

## 代码约定
- freezed 4 用 `abstract class with _$X`。
- Retrofit API 文件 part 名为 `.g.dart`；返回类型使用非前缀导入的 core 类型。
- 共享依赖容器 `appLocator`（ui_kit），宿主 `@InjectableInit()` 初始化。
- 跨包路由由宿主显式定义 PageRouteInfo 子类，不依赖 auto_route 跨包扫描。
