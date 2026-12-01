import 'package:injectable/injectable.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'di.config.dart';

@InjectableInit()
Future<void> configureDependencies() async => appLocator.init();
