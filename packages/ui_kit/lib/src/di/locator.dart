import 'package:get_it/get_it.dart';

/// 全应用共享的依赖容器。宿主 App 用 `@InjectableInit()` 初始化它。
final GetIt appLocator = GetIt.instance;
