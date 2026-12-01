import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// 宿主使用的缓存根目录：应用支持目录（iOS/Android/桌面均可写、不进备份）。
///
/// 单独放在这里，避免 [CachedBooksSource] 直接依赖 Flutter 插件，
/// 使缓存逻辑可以在纯 Dart 环境下测试。
Future<Directory> booksCacheSupportDirectory() => getApplicationSupportDirectory();
