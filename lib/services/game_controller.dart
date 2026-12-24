import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../engine/ludo_game.dart';
import 'sound_service.dart';

const String kServerUrl = 'https://ludo-party-11f0.onrender.com';

class GameController extends ChangeNotifier {
  io.Socket? _socket;
  bool _connected = false;
  bool _connecting = false;
  String? _error;
  String _myUid = '';
  String _roomCode = '';
  RoomState? _room;

  // Local match state
  bool _isLocal = false;
  LudoGame? _localGame;
  List<bool> _localBots = [];
  List<String> _localNames = [];
  Timer? _botTimer;
  int _lastRollId = 0;
  int _lastMoveId = 0;
  bool _wasOver = false;

  bool get connected => _connected;
  bool get connecting => _connecting;
  String? get error => _error;
  String get myUid => _myUid;
  String get roomCode => _roomCode;
  RoomState? get room => _room;
  bool get isLocal => _isLocal;

  bool get isHost {
    if (_isLocal) return true;
    return _room != null && _room!.host == _myUid;
  }

  int get mySeat {
    if (_room == null) return -1;
    if (_isLocal) {
      return _room!.game?.turn ?? 0;
    }
    return _room!.players.indexWhere((p) => p.uid == _myUid);
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // ===================== LOCAL PASS-AND-PLAY / VS BOTS =====================

  void startLocalMatch({
    required List<String> names,
    required List<bool> isBot,
    int tokensPerPlayer = 4,
    String mode = 'first',
    bool quick = false,
  }) {
    _disconnectSocket();
    _botTimer?.cancel();
    _isLocal = true;
    _roomCode = 'LOCAL';
    _myUid = 'local_host';
    _localNames = List<String>.from(names);
    _localBots = List<bool>.from(isBot);
    _lastRollId = 0;
    _lastMoveId = 0;
    _wasOver = false;

    _localGame = LudoGame(
      n: names.length,
      tokensPerPlayer: tokensPerPlayer,
      mode: mode,
      quick: quick,
      names: names,
    );
    _syncLocalRoomState();
    _scheduleLocalBotIfNeeded();
  }

  void _syncLocalRoomState() {
    final g = _localGame;
    if (g == null) return;
    final order = g.over ? g.ranking : g.finished;
    final ranks = <int, int>{};
    for (int i = 0; i < order.length; i++) {
      ranks[order[i]] = i + 1;
    }
    final players = <PlayerState>[];
    for (int i = 0; i < g.n; i++) {
      players.add(PlayerState(
        uid: i == 0 ? 'local_host' : 'local_$i',
        name: _localNames[i],
        bot: _localBots[i],
        color: i,
        connected: true,
        away: false,
        tokens: List<int>.from(g.tokens[i]),
        home: g.tokens[i].where((x) => x == g.home).length,
        rank: ranks[i],
        stats: g.stats[i],
      ));
    }
    _room = RoomState(
      code: 'LOCAL',
      phase: g.over ? 'finished' : 'playing',
      cfg: RoomConfig(
        maxPlayers: g.n,
        tokens: g.k,
        mode: g.mode,
        quick: g.quick,
      ),
      host: 'local_host',
      matchNo: 1,
      local: true,
      players: players,
      game: g.snapshot(),
      startsIn: 0,
      turnLeft: null,
    );
    _handleSoundTriggers(_room!);
    notifyListeners();
  }

  void _scheduleLocalBotIfNeeded() {
    _botTimer?.cancel();
    final g = _localGame;
    if (g == null || g.over) return;

    if (g.phase == 'move' && g.legal.isEmpty) {
      _botTimer = Timer(const Duration(milliseconds: 550), () {
        if (_localGame == null || _localGame!.over) return;
        _localGame!.passTurn();
        _syncLocalRoomState();
        _scheduleLocalBotIfNeeded();
      });
      return;
    }

    final currentIsBot = _localBots[g.turn];
    if (!currentIsBot) {
      if (g.phase == 'move') {
        final forced = g.forcedToken();
        if (forced != null) {
          _botTimer = Timer(const Duration(milliseconds: 350), () {
            if (_localGame == null || _localGame!.over) return;
            _localGame!.move(forced);
            _syncLocalRoomState();
            _scheduleLocalBotIfNeeded();
          });
        }
      }
      return;
    }

    _botTimer = Timer(const Duration(milliseconds: 650), () {
      final game = _localGame;
      if (game == null || game.over) return;
      if (game.phase == 'roll') {
        game.roll();
        _syncLocalRoomState();
        _scheduleLocalBotIfNeeded();
      } else if (game.phase == 'move') {
        if (game.legal.isEmpty) {
          game.passTurn();
        } else {
          final tok = game.chooseToken();
          game.move(tok);
        }
        _syncLocalRoomState();
        _scheduleLocalBotIfNeeded();
      }
    });
  }

  // ===================== ONLINE SOCKET.IO =====================

  void _ensureSocket() {
    if (_socket != null) return;
    _connecting = true;
    notifyListeners();

    final socket = io.io(
      kServerUrl,
      io.OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .disableAutoConnect()
          .enableReconnection()
          .build(),
    );

    socket.onConnect((_) {
      _connected = true;
      _connecting = false;
      _error = null;
      notifyListeners();
    });

    socket.onDisconnect((_) {
      _connected = false;
      notifyListeners();
    });

    socket.onConnectError((err) {
      _connected = false;
      _connecting = false;
      _error = 'Unable to connect to game server. Check internet connection.';
      notifyListeners();
    });

    socket.on('joined', (data) async {
      if (data is Map) {
        _roomCode = (data['code'] ?? '').toString();
        _myUid = (data['uid'] ?? '').toString();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('ludo_room', _roomCode);
        await prefs.setString('ludo_uid', _myUid);
        notifyListeners();
      }
    });

    socket.on('state', (data) {
      if (data is Map) {
        _room = RoomState.fromJson(Map<String, dynamic>.from(data));
        _handleSoundTriggers(_room!);
        notifyListeners();
      }
    });

    socket.on('error_msg', (data) {
      if (data is Map) {
        _error = (data['message'] ?? 'Unknown error').toString();
        notifyListeners();
      }
    });

    socket.on('left', (_) => _clearOnlineRoom());
    socket.on('kicked', (_) {
      _error = 'You were removed from the room.';
      _clearOnlineRoom();
    });
    socket.on('rejoin_failed', (_) => _clearOnlineRoom());

    _socket = socket;
    socket.connect();
  }

  void _clearOnlineRoom() async {
    _room = null;
    _roomCode = '';
    _myUid = '';
    _lastRollId = 0;
    _lastMoveId = 0;
    _wasOver = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('ludo_room');
    await prefs.remove('ludo_uid');
    notifyListeners();
  }

  void _disconnectSocket() {
    _socket?.dispose();
    _socket = null;
    _connected = false;
    _connecting = false;
  }

  void createOnlineRoom({
    required String name,
    int maxPlayers = 4,
    int tokens = 4,
    String mode = 'first',
    bool quick = false,
  }) {
    _isLocal = false;
    _botTimer?.cancel();
    _localGame = null;
    _lastRollId = 0;
    _lastMoveId = 0;
    _wasOver = false;
    _ensureSocket();

    void emitCreate() {
      _socket?.emit('create', {
        'name': name,
        'max_players': maxPlayers,
        'tokens': tokens,
        'mode': mode,
        'quick': quick,
      });
    }

    if (_connected) {
      emitCreate();
    } else {
      _socket?.once('connect', (_) => emitCreate());
    }
  }

  void joinOnlineRoom({required String code, required String name}) {
    _isLocal = false;
    _botTimer?.cancel();
    _localGame = null;
    _lastRollId = 0;
    _lastMoveId = 0;
    _wasOver = false;
    _ensureSocket();

    void emitJoin() {
      _socket?.emit('join', {
        'code': code.trim().toUpperCase(),
        'name': name,
      });
    }

    if (_connected) {
      emitJoin();
    } else {
      _socket?.once('connect', (_) => emitJoin());
    }
  }

  void addBot() {
    if (!_isLocal) _socket?.emit('add_bot', {});
  }

  void kickPlayer(String uid) {
    if (!_isLocal) _socket?.emit('kick', {'uid': uid});
  }

  void startOnlineGame() {
    if (!_isLocal) _socket?.emit('start', {});
  }

  void rollDice() {
    if (_isLocal) {
      final g = _localGame;
      if (g == null || g.over || g.phase != 'roll' || _localBots[g.turn]) return;
      g.roll();
      _syncLocalRoomState();
      _scheduleLocalBotIfNeeded();
    } else {
      _socket?.emit('roll', {});
    }
  }

  void moveToken(int token) {
    if (_isLocal) {
      final g = _localGame;
      if (g == null || g.over || g.phase != 'move' || _localBots[g.turn]) return;
      if (!g.legal.contains(token)) return;
      g.move(token);
      _syncLocalRoomState();
      _scheduleLocalBotIfNeeded();
    } else {
      _socket?.emit('move', {'token': token});
    }
  }

  void playAgain() {
    if (_isLocal) {
      startLocalMatch(
        names: _localNames,
        isBot: _localBots,
        tokensPerPlayer: _localGame?.k ?? 4,
        mode: _localGame?.mode ?? 'first',
        quick: _localGame?.quick ?? false,
      );
    } else {
      _socket?.emit('again', {});
    }
  }

  void leaveRoom() {
    _botTimer?.cancel();
    if (_isLocal) {
      _localGame = null;
      _room = null;
      _roomCode = '';
      _isLocal = false;
      notifyListeners();
    } else {
      _socket?.emit('leave', {});
      _clearOnlineRoom();
    }
  }

  void _handleSoundTriggers(RoomState r) {
    final g = r.game;
    if (g == null) return;
    if (g.rollId > _lastRollId) {
      _lastRollId = g.rollId;
      SoundService.instance.play('roll');
      if (g.phase == 'move' && g.legal.isEmpty) {
        Future.delayed(const Duration(milliseconds: 280), () {
          SoundService.instance.play('nomove');
        });
      }
    }
    final lm = g.lastMove;
    if (lm != null && lm.id > _lastMoveId) {
      _lastMoveId = lm.id;
      if (lm.captured.isNotEmpty) {
        SoundService.instance.play('capture');
      } else if (lm.to == g.home) {
        SoundService.instance.play('home');
      } else if (lm.from == -1) {
        SoundService.instance.play('enter');
      } else {
        SoundService.instance.play('step');
      }
    }
    if (g.over && !_wasOver) {
      _wasOver = true;
      SoundService.instance.play('win');
    } else if (!g.over) {
      _wasOver = false;
    }
  }

  @override
  void dispose() {
    _botTimer?.cancel();
    _disconnectSocket();
    super.dispose();
  }
}
