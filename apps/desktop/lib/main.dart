import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:word_atlas_storage/storage.dart';
import 'package:word_atlas_ui_kit/ui_kit.dart';

import 'src/app.dart';
import 'src/desktop_shell/bootstrap.dart';
import 'src/di.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  await appLocator<LocalProgressStore>().initialize();
  runApp(
    const ProviderScope(child: DesktopShellBootstrap(child: WordAtlasApp())),
  );
}
