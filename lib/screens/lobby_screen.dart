import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/game_controller.dart';

class LobbyScreen extends StatelessWidget {
  final GameController controller;
  const LobbyScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final room = controller.room!;
    final isHost = controller.isHost;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text('Room ${room.code}'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: controller.leaveRoom,
        ),
        actions: [
          IconButton(
            tooltip: 'Copy Room Code',
            icon: const Icon(Icons.copy_rounded),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: room.code));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Copied room code: ${room.code}')),
              );
            },
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF0F172A),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  const Text(
                    'Share this code with friends',
                    style: TextStyle(color: Colors.white60),
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    room.code,
                    style: const TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 6,
                      color: Color(0xFF38BDF8),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${room.players.length} / ${room.cfg.maxPlayers} players · '
                    '${room.cfg.tokens} tokens · ${room.cfg.mode}',
                    style: const TextStyle(fontSize: 13, color: Colors.white60),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'Players',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: room.players.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final p = room.players[i];
                  return ListTile(
                    tileColor: const Color(0xFF0F172A),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFF38BDF8).withValues(alpha: 0.2),
                      child: Icon(
                        p.bot ? Icons.smart_toy_rounded : Icons.person_rounded,
                        color: const Color(0xFF38BDF8),
                      ),
                    ),
                    title: Text(
                      p.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      p.uid == room.host
                          ? 'Host'
                          : (p.bot ? 'AI Bot' : 'Online Player'),
                      style: const TextStyle(color: Colors.white60),
                    ),
                    trailing: isHost && p.uid != controller.myUid
                        ? IconButton(
                            icon: const Icon(Icons.close, color: Colors.redAccent),
                            onPressed: () => controller.kickPlayer(p.uid),
                          )
                        : null,
                  );
                },
              ),
            ),
            if (isHost) ...[
              if (room.players.length < room.cfg.maxPlayers)
                OutlinedButton.icon(
                  onPressed: controller.addBot,
                  icon: const Icon(Icons.smart_toy_outlined),
                  label: const Text('Add AI Bot'),
                ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: room.players.length >= 2
                    ? controller.startOnlineGame
                    : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: const Color(0xFF38BDF8),
                  foregroundColor: const Color(0xFF070B1A),
                ),
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text(
                  'Start Match',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
            ] else
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Waiting for host to start the match...',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
