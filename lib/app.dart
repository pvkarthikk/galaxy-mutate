import 'package:flame/game.dart';
import 'package:material_ui/material_ui.dart';

import 'game/galaxy_mutate_game.dart';

/// Top-level Flutter application hosting the Flame [GameWidget].
class GalaxyMutateApp extends StatelessWidget {
  /// Creates the [GalaxyMutateApp], optionally accepting a custom [gameFactory]
  /// for tests.
  const GalaxyMutateApp({super.key, this.gameFactory});

  /// Factory used to construct the [GalaxyMutateGame] instance.
  final GalaxyMutateGame Function()? gameFactory;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Galaxy Mutate',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        body: GameWidget<GalaxyMutateGame>.controlled(
          gameFactory: gameFactory ?? GalaxyMutateGame.new,
        ),
      ),
    );
  }
}
