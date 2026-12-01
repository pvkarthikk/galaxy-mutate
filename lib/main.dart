import 'dart:async';

import 'package:flame/flame.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'data/app_update_controller.dart';
import 'data/local_json_save_repository.dart';
import 'data/session_controller.dart';
import 'ui/aegis_hive_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
  ]);
  await Flame.device.fullScreen();

  final sessionController = SessionController(
    diskRepository: LocalJsonSaveRepository(),
  );
  await sessionController.initialize();

  final updateController = AppUpdateController();
  unawaited(updateController.initialize(autoCheck: true));

  runApp(
    AegisHiveApp(
      sessionController: sessionController,
      updateController: updateController,
    ),
  );
}
