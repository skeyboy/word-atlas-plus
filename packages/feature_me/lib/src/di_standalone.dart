import 'package:injectable/injectable.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'di_standalone.config.dart';

@InjectableInit()
Future<void> configureStandalone() async => appLocator.init();
