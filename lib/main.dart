import 'package:flame/flame.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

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

  runApp(AegisHiveApp(sessionController: sessionController));
}
