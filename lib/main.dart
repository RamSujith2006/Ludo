import 'package:flutter/material.dart';

import 'screens/game_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lobby_screen.dart';
import 'services/game_controller.dart';
import 'services/sound_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SoundService.instance.init();
  runApp(const LudrivaApp());
}

class LudrivaApp extends StatefulWidget {
  const LudrivaApp({super.key});

  @override
  State<LudrivaApp> createState() => _LudrivaAppState();
}

class _LudrivaAppState extends State<LudrivaApp> {
  late final GameController _controller;

  @override
  void initState() {
    super.initState();
    _controller = GameController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ludriva - Ludo 8',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF070B1A),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          surface: Color(0xFF0F172A),
        ),
      ),
      home: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final room = _controller.room;
          if (room == null) {
            return HomeScreen(controller: _controller);
          }
          if (room.phase == 'lobby' || room.game == null) {
            return LobbyScreen(controller: _controller);
          }
          return GameScreen(controller: _controller);
        },
      ),
    );
  }
}
