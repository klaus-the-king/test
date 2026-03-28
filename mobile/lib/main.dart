import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'data/services/local_game_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final gameService = LocalGameService();
  await gameService.init();

  runApp(
    ProviderScope(
      overrides: [
        localGameServiceProvider.overrideWithValue(gameService),
      ],
      child: const CyclerApp(),
    ),
  );
}
