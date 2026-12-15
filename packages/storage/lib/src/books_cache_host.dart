import 'dart:io';

import 'recovery_snapshot.dart';

/// 宿主使用的缓存根目录。
///
/// 落在跨卸载持久化的隐藏目录 `<Documents>/.word-atlas` 下：
/// - 桌面端 Documents 是用户目录，app 删除后缓存保留，重装可直接复用；
/// - 移动端该目录在应用沙盒内，卸载仍会被系统清除（见 docs/recovery-snapshot.md）。
///
/// 单独放在这里，使 [CachedBooksSource] 等 network 层不依赖 Flutter 插件，
/// 目录以函数形式注入，纯 Dart 测试用临时目录替换即可。
Future<Directory> booksCacheSupportDirectory() => persistentRootDirectory();
