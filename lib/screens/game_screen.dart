import 'package:flutter/material.dart';

import '../board/board_layout.dart';
import '../board/ludo_board_widget.dart';
import '../engine/ludo_game.dart';
import '../services/game_controller.dart';
import '../services/sound_service.dart';

class GameScreen extends StatefulWidget {
  final GameController controller;
  const GameScreen({super.key, required this.controller});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  bool _muted = SoundService.instance.muted;

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final room = ctrl.room!;
    final g = room.game!;
    final layout = BoardLayout.build(g);

    final isMyTurn = ctrl.isLocal
        ? !room.players[g.turn].bot
        : (g.turn == ctrl.mySeat);
    final canRoll = isMyTurn && g.phase == 'roll' && !g.over;
    final canMove = isMyTurn && g.phase == 'move' && !g.over;
    final currentPlayer = room.players[g.turn];

    String statusText;
    if (room.phase == 'starting') {
      statusText = 'Starting in ${room.startsIn.ceil()}s...';
    } else if (g.over) {
      statusText = 'Match Over!';
    } else if (currentPlayer.bot) {
      statusText = '${currentPlayer.name} (Bot) is thinking...';
    } else if (canRoll) {
      statusText = ctrl.isLocal
          ? '${currentPlayer.name}\'s turn — Tap Dice to Roll'
          : 'Your turn — Tap Dice to Roll';
    } else if (canMove) {
      statusText = g.legal.isEmpty
          ? 'No legal moves...'
          : 'Tap a glowing token to move (${g.dice})';
    } else {
      statusText = 'Waiting for ${currentPlayer.name}...';
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave(context, ctrl);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              // Top bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => _confirmLeave(context, ctrl),
                    ),
                    Text(
                      ctrl.isLocal ? 'Local Match' : 'Room ${room.code}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    if (room.turnLeft != null && !g.over)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${room.turnLeft!.ceil()}s',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF38BDF8),
                          ),
                        ),
                      ),
                    IconButton(
                      icon: Icon(
                        _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      ),
                      onPressed: () async {
                        await SoundService.instance.toggleMute();
                        setState(() => _muted = SoundService.instance.muted);
                      },
                    ),
                  ],
                ),
              ),

              // Player chips
              SizedBox(
                height: 46,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: room.players.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final p = room.players[i];
                    final active = i == g.turn && !g.over;
                    final col = layout.colors[i];
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: active
                            ? col.withValues(alpha: 0.25)
                            : const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: active ? col : Colors.white12,
                          width: active ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: col,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            p.name,
                            style: TextStyle(
                              fontWeight:
                                  active ? FontWeight.w800 : FontWeight.w500,
                              fontSize: 13,
                            ),
                          ),
                          if (p.bot) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.smart_toy,
                                size: 13, color: Colors.white60),
                          ],
                          const SizedBox(width: 6),
                          Text(
                            '${p.home}/${g.k}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              // Board
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Center(
                    child: LudoBoardWidget(
                      room: room,
                      mySeat: ctrl.mySeat,
                      canAct: canMove,
                      onTapToken: ctrl.moveToken,
                    ),
                  ),
                ),
              ),

              // Recent log line
              if (g.log.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    g.log.last.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                ),

              // Bottom Dice & Action Bar
              Container(
                margin: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: canRoll
                        ? layout.colors[g.turn]
                        : Colors.white12,
                    width: canRoll ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: canRoll ? ctrl.rollDice : null,
                      child: _DiceWidget(
                        value: g.dice,
                        enabled: canRoll,
                        accentColor: layout.colors[g.turn],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            statusText,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (g.over) ...[
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                if (ctrl.isHost)
                                  FilledButton(
                                    onPressed: ctrl.playAgain,
                                    child: const Text('Play Again'),
                                  ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: ctrl.leaveRoom,
                                  child: const Text('Home'),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmLeave(BuildContext context, GameController ctrl) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('Leave Match?'),
        content: const Text('Are you sure you want to exit to the home screen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              ctrl.leaveRoom();
            },
            child: const Text('Leave'),
          ),
        ],
      ),
    );
  }
}

class _DiceWidget extends StatelessWidget {
  final int? value;
  final bool enabled;
  final Color accentColor;

  const _DiceWidget({
    required this.value,
    required this.enabled,
    required this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        color: enabled ? Colors.white : const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: enabled ? accentColor : Colors.white24,
          width: enabled ? 3 : 1.5,
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: accentColor.withValues(alpha: 0.45),
                  blurRadius: 12,
                ),
              ]
            : null,
      ),
      child: value == null
          ? Icon(
              Icons.casino_rounded,
              size: 32,
              color: enabled ? const Color(0xFF0F172A) : Colors.white54,
            )
          : CustomPaint(
              painter: _DicePipsPainter(
                value: value!,
                pipColor: enabled ? const Color(0xFF0F172A) : Colors.white,
              ),
            ),
    );
  }
}

class _DicePipsPainter extends CustomPainter {
  final int value;
  final Color pipColor;

  _DicePipsPainter({required this.value, required this.pipColor});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = pipColor;
    final r = size.width * 0.095;
    final c = size.width / 2;
    final lo = size.width * 0.25;
    final hi = size.width * 0.75;

    final pts = <Offset>[];
    if (value == 1 || value == 3 || value == 5) pts.add(Offset(c, c));
    if (value >= 2) {
      pts.addAll([Offset(lo, lo), Offset(hi, hi)]);
    }
    if (value >= 4) {
      pts.addAll([Offset(hi, lo), Offset(lo, hi)]);
    }
    if (value == 6) {
      pts.addAll([Offset(lo, c), Offset(hi, c)]);
    }
    for (final pt in pts) {
      canvas.drawCircle(pt, r, p);
    }
  }

  @override
  bool shouldRepaint(covariant _DicePipsPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.pipColor != pipColor;
}
