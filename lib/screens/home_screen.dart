import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/game_controller.dart';
import '../services/sound_service.dart';

class HomeScreen extends StatefulWidget {
  final GameController controller;
  const HomeScreen({super.key, required this.controller});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _nameCtrl = TextEditingController(text: 'Player 1');
  final _codeCtrl = TextEditingController();
  bool _muted = SoundService.instance.muted;

  @override
  void initState() {
    super.initState();
    _loadName();
  }

  Future<void> _loadName() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('ludo_name');
    if (saved != null && saved.isNotEmpty && mounted) {
      _nameCtrl.text = saved;
    }
  }

  Future<void> _saveName() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('ludo_name', _nameCtrl.text.trim());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _openLocalSetup() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _LocalSetupSheet(
        defaultName: _nameCtrl.text.trim().isEmpty ? 'You' : _nameCtrl.text.trim(),
        onStart: (names, bots, tokens, mode, quick) {
          Navigator.pop(context);
          widget.controller.startLocalMatch(
            names: names,
            isBot: bots,
            tokensPerPlayer: tokens,
            mode: mode,
            quick: quick,
          );
        },
      ),
    );
  }

  void _openOnlineCreate() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _OnlineCreateSheet(
        onCreate: (maxPlayers, tokens, mode, quick) async {
          Navigator.pop(context);
          await _saveName();
          widget.controller.createOnlineRoom(
            name: _nameCtrl.text.trim().isEmpty ? 'Player' : _nameCtrl.text.trim(),
            maxPlayers: maxPlayers,
            tokens: tokens,
            mode: mode,
            quick: quick,
          );
        },
      ),
    );
  }

  void _joinRoom() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid room code')),
      );
      return;
    }
    await _saveName();
    widget.controller.joinOnlineRoom(
      code: code,
      name: _nameCtrl.text.trim().isEmpty ? 'Player' : _nameCtrl.text.trim(),
    );
  }

  void _showRules() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        title: const Text('How to Play Ludriva (Ludo 8)'),
        content: const SingleChildScrollView(
          child: Text(
            '• 2–4 Players: Classic 4-arm 52-cell square board.\n'
            '• 5–6 Players: Hexagonal 6-arm 78-cell board.\n'
            '• 7–8 Players: Octagonal 8-arm 104-cell board.\n\n'
            '• Roll a 6 (or any number in Quick Start) to bring a token out.\n'
            '• Rolling a 6, capturing an opponent, or reaching Home grants an extra roll.\n'
            '• Three 6s in a row forfeits your turn.\n'
            '• Colored Start cells and Star (★) cells are safe zones.\n'
            '• Exact roll is required to enter the center Home triangle.',
            style: TextStyle(height: 1.5, color: Colors.white70),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'static/logo.jpg',
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ludriva · Ludo 8',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '2–8 Player Online & Offline Ludo',
                          style: TextStyle(fontSize: 13, color: Colors.white60),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _muted ? 'Unmute sounds' : 'Mute sounds',
                    onPressed: () async {
                      await SoundService.instance.toggleMute();
                      setState(() => _muted = SoundService.instance.muted);
                    },
                    icon: Icon(
                      _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      color: Colors.white70,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Rules',
                    onPressed: _showRules,
                    icon: const Icon(Icons.help_outline_rounded, color: Colors.white70),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Hero card
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset('static/hero-board.jpg', fit: BoxFit.cover),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              const Color(0xFF070B1A).withValues(alpha: 0.85),
                            ],
                          ),
                        ),
                      ),
                      const Positioned(
                        left: 16,
                        right: 16,
                        bottom: 14,
                        child: Text(
                          'Play with up to 8 friends on Classic, Hex, or Octagonal boards.',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Error banner
              if (ctrl.error != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.redAccent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          ctrl.error!,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: ctrl.clearError,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Primary Play Local / vs Bots button
              FilledButton.icon(
                onPressed: _openLocalSetup,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: const Color(0xFF38BDF8),
                  foregroundColor: const Color(0xFF070B1A),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.smart_toy_rounded, size: 24),
                label: const Text(
                  'Play Local / vs AI Bots (Offline)',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 16),

              // Online Multiplayer Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF0F172A),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.public_rounded, color: Color(0xFF38BDF8)),
                        const SizedBox(width: 8),
                        const Text(
                          'Online Multiplayer',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        if (ctrl.connecting)
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Your Name',
                        filled: true,
                        fillColor: const Color(0xFF1E293B),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _openOnlineCreate,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(color: Color(0xFF38BDF8)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      icon: const Icon(Icons.add_circle_outline),
                      label: const Text(
                        'Create Online Room',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _codeCtrl,
                            textCapitalization: TextCapitalization.characters,
                            decoration: InputDecoration(
                              hintText: 'Room Code (e.g. ABCDE)',
                              filled: true,
                              fillColor: const Color(0xFF1E293B),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilledButton(
                          onPressed: _joinRoom,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Join',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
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
}

class _LocalSetupSheet extends StatefulWidget {
  final String defaultName;
  final void Function(
    List<String> names,
    List<bool> bots,
    int tokens,
    String mode,
    bool quick,
  ) onStart;

  const _LocalSetupSheet({required this.defaultName, required this.onStart});

  @override
  State<_LocalSetupSheet> createState() => _LocalSetupSheetState();
}

class _LocalSetupSheetState extends State<_LocalSetupSheet> {
  int _players = 4;
  int _tokens = 4;
  String _mode = 'first';
  bool _quick = false;
  late List<TextEditingController> _ctrls;
  late List<bool> _bots;

  @override
  void initState() {
    super.initState();
    _ctrls = List.generate(
      8,
      (i) => TextEditingController(
        text: i == 0 ? widget.defaultName : 'Bot $i',
      ),
    );
    _bots = List.generate(8, (i) => i != 0);
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, scrollCtrl) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: ListView(
          controller: scrollCtrl,
          children: [
            const Text(
              'Local / AI Match Setup',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            Text('Players: $_players', style: const TextStyle(fontWeight: FontWeight.w600)),
            Slider(
              value: _players.toDouble(),
              min: 2,
              max: 8,
              divisions: 6,
              label: '$_players',
              onChanged: (v) => setState(() => _players = v.round()),
            ),
            Text('Tokens per player: $_tokens', style: const TextStyle(fontWeight: FontWeight.w600)),
            Slider(
              value: _tokens.toDouble(),
              min: 1,
              max: 4,
              divisions: 3,
              label: '$_tokens',
              onChanged: (v) => setState(() => _tokens = v.round()),
            ),
            Row(
              children: [
                Expanded(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Quick Start'),
                    subtitle: const Text('Any roll exits yard'),
                    value: _quick,
                    onChanged: (v) => setState(() => _quick = v),
                  ),
                ),
              ],
            ),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'first', label: Text('First to Finish')),
                ButtonSegment(value: 'ranking', label: Text('Full Ranking')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 14),
            for (int i = 0; i < _players; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrls[i],
                        decoration: InputDecoration(
                          labelText: 'Seat ${i + 1}',
                          isDense: true,
                          filled: true,
                          fillColor: const Color(0xFF1E293B),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilterChip(
                      label: Text(_bots[i] ? 'Bot' : 'Human'),
                      selected: _bots[i],
                      onSelected: (v) {
                        setState(() {
                          _bots[i] = v;
                          if (v && _ctrls[i].text.startsWith('Player')) {
                            _ctrls[i].text = 'Bot $i';
                          } else if (!v && _ctrls[i].text.startsWith('Bot')) {
                            _ctrls[i].text = 'Player ${i + 1}';
                          }
                        });
                      },
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                final names = List.generate(
                  _players,
                  (i) => _ctrls[i].text.trim().isEmpty
                      ? 'Player ${i + 1}'
                      : _ctrls[i].text.trim(),
                );
                widget.onStart(
                  names,
                  _bots.sublist(0, _players),
                  _tokens,
                  _mode,
                  _quick,
                );
              },
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: const Color(0xFF38BDF8),
                foregroundColor: const Color(0xFF070B1A),
              ),
              child: const Text(
                'Start Match',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnlineCreateSheet extends StatefulWidget {
  final void Function(int maxPlayers, int tokens, String mode, bool quick) onCreate;
  const _OnlineCreateSheet({required this.onCreate});

  @override
  State<_OnlineCreateSheet> createState() => _OnlineCreateSheetState();
}

class _OnlineCreateSheetState extends State<_OnlineCreateSheet> {
  int _maxPlayers = 4;
  int _tokens = 4;
  String _mode = 'first';
  bool _quick = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Create Online Room',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          Text('Max Players: $_maxPlayers'),
          Slider(
            value: _maxPlayers.toDouble(),
            min: 2,
            max: 8,
            divisions: 6,
            onChanged: (v) => setState(() => _maxPlayers = v.round()),
          ),
          Text('Tokens: $_tokens'),
          Slider(
            value: _tokens.toDouble(),
            min: 1,
            max: 4,
            divisions: 3,
            onChanged: (v) => setState(() => _tokens = v.round()),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Quick Start'),
            value: _quick,
            onChanged: (v) => setState(() => _quick = v),
          ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'first', label: Text('First to Finish')),
              ButtonSegment(value: 'ranking', label: Text('Full Ranking')),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => widget.onCreate(_maxPlayers, _tokens, _mode, _quick),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              backgroundColor: const Color(0xFF38BDF8),
              foregroundColor: const Color(0xFF070B1A),
            ),
            child: const Text(
              'Create Room',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
