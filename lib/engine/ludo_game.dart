import 'dart:math';

const int kMinPlayers = 2;
const int kMaxPlayers = 8;

class RuleError implements Exception {
  final String message;
  RuleError(this.message);
  @override
  String toString() => message;
}

int segmentSize(int n) => n <= 8 ? 13 : 6;

int defaultTokens(int n) => n <= 8 ? 4 : 2;

List<int> boardSlots(int n) {
  if (n == 2) return [0, 2];
  if (n == 3) return [0, 1, 2];
  return List<int>.generate(n, (i) => i);
}

class MoveChoice {
  final int token;
  final int from;
  final int to;
  final int capture;
  final bool home;
  final bool lane;
  final bool enter;

  const MoveChoice({
    required this.token,
    required this.from,
    required this.to,
    required this.capture,
    required this.home,
    required this.lane,
    required this.enter,
  });

  factory MoveChoice.fromJson(Map<String, dynamic> j) => MoveChoice(
        token: (j['token'] as num).toInt(),
        from: (j['from'] as num).toInt(),
        to: (j['to'] as num).toInt(),
        capture: (j['capture'] as num?)?.toInt() ?? 0,
        home: j['home'] == true,
        lane: j['lane'] == true,
        enter: j['enter'] == true,
      );
}

class LastMove {
  final int id;
  final int seat;
  final int token;
  final int from;
  final int to;
  final int roll;
  final List<List<int>> captured;

  const LastMove({
    required this.id,
    required this.seat,
    required this.token,
    required this.from,
    required this.to,
    required this.roll,
    required this.captured,
  });

  factory LastMove.fromJson(Map<String, dynamic> j) {
    final rawCap = (j['captured'] as List?) ?? const [];
    return LastMove(
      id: (j['id'] as num).toInt(),
      seat: (j['seat'] as num).toInt(),
      token: (j['token'] as num).toInt(),
      from: (j['from'] as num).toInt(),
      to: (j['to'] as num).toInt(),
      roll: (j['roll'] as num).toInt(),
      captured: rawCap
          .map((e) => (e as List).map((x) => (x as num).toInt()).toList())
          .toList(),
    );
  }
}

class LogEntry {
  final int seat;
  final String text;
  const LogEntry({required this.seat, required this.text});

  factory LogEntry.fromJson(Map<String, dynamic> j) => LogEntry(
        seat: (j['seat'] as num?)?.toInt() ?? 0,
        text: (j['text'] ?? '').toString(),
      );
}

class PlayerStats {
  int rolls;
  int sixes;
  int captures;
  int captured;
  int moves;

  PlayerStats({
    this.rolls = 0,
    this.sixes = 0,
    this.captures = 0,
    this.captured = 0,
    this.moves = 0,
  });

  factory PlayerStats.fromJson(Map<String, dynamic>? j) {
    if (j == null) return PlayerStats();
    return PlayerStats(
      rolls: (j['rolls'] as num?)?.toInt() ?? 0,
      sixes: (j['sixes'] as num?)?.toInt() ?? 0,
      captures: (j['captures'] as num?)?.toInt() ?? 0,
      captured: (j['captured'] as num?)?.toInt() ?? 0,
      moves: (j['moves'] as num?)?.toInt() ?? 0,
    );
  }
}

class PlayerState {
  final String uid;
  final String name;
  final bool bot;
  final int color;
  final bool connected;
  final bool away;
  final List<int> tokens;
  final int home;
  final int? rank;
  final PlayerStats stats;

  const PlayerState({
    required this.uid,
    required this.name,
    required this.bot,
    required this.color,
    required this.connected,
    required this.away,
    required this.tokens,
    required this.home,
    required this.rank,
    required this.stats,
  });

  factory PlayerState.fromJson(Map<String, dynamic> j) => PlayerState(
        uid: (j['uid'] ?? '').toString(),
        name: (j['name'] ?? 'Player').toString(),
        bot: j['bot'] == true,
        color: (j['color'] as num?)?.toInt() ?? 0,
        connected: j['connected'] != false,
        away: j['away'] == true,
        tokens: ((j['tokens'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        home: (j['home'] as num?)?.toInt() ?? 0,
        rank: (j['rank'] as num?)?.toInt(),
        stats: PlayerStats.fromJson(j['stats'] as Map<String, dynamic>?),
      );
}

class GameSnapshot {
  final int n;
  final int k;
  final int seg;
  final int l;
  final int ringLen;
  final List<int> slots;
  final int home;
  final int lane;
  final List<int> safe;
  final String mode;
  final bool quick;
  final int turn;
  final String phase; // "roll" | "move" | "over"
  final int? dice;
  final int rollId;
  final List<int> legal;
  final List<MoveChoice> moves;
  final LastMove? lastMove;
  final List<LogEntry> log;
  final bool over;

  const GameSnapshot({
    required this.n,
    required this.k,
    required this.seg,
    required this.l,
    required this.ringLen,
    required this.slots,
    required this.home,
    required this.lane,
    required this.safe,
    required this.mode,
    required this.quick,
    required this.turn,
    required this.phase,
    required this.dice,
    required this.rollId,
    required this.legal,
    required this.moves,
    required this.lastMove,
    required this.log,
    required this.over,
  });

  factory GameSnapshot.fromJson(Map<String, dynamic> j) => GameSnapshot(
        n: (j['n'] as num).toInt(),
        k: (j['k'] as num).toInt(),
        seg: (j['seg'] as num).toInt(),
        l: (j['L'] as num).toInt(),
        ringLen: (j['ring_len'] as num).toInt(),
        slots: ((j['slots'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        home: (j['home'] as num).toInt(),
        lane: (j['lane'] as num).toInt(),
        safe: ((j['safe'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        mode: (j['mode'] ?? 'first').toString(),
        quick: j['quick'] == true,
        turn: (j['turn'] as num).toInt(),
        phase: (j['phase'] ?? 'roll').toString(),
        dice: (j['dice'] as num?)?.toInt(),
        rollId: (j['roll_id'] as num?)?.toInt() ?? 0,
        legal: ((j['legal'] as List?) ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        moves: ((j['moves'] as List?) ?? const [])
            .map((e) => MoveChoice.fromJson(e as Map<String, dynamic>))
            .toList(),
        lastMove: j['last_move'] != null
            ? LastMove.fromJson(j['last_move'] as Map<String, dynamic>)
            : null,
        log: ((j['log'] as List?) ?? const [])
            .map((e) => LogEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        over: j['over'] == true,
      );
}

class RoomConfig {
  final int maxPlayers;
  final int tokens;
  final String mode;
  final bool quick;

  const RoomConfig({
    this.maxPlayers = 4,
    this.tokens = 4,
    this.mode = 'first',
    this.quick = false,
  });

  factory RoomConfig.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const RoomConfig();
    return RoomConfig(
      maxPlayers: (j['max_players'] as num?)?.toInt() ?? 4,
      tokens: (j['tokens'] as num?)?.toInt() ?? 4,
      mode: (j['mode'] ?? 'first').toString(),
      quick: j['quick'] == true,
    );
  }
}

class RoomState {
  final String code;
  final String phase; // "lobby" | "starting" | "playing" | "finished"
  final RoomConfig cfg;
  final String host;
  final int matchNo;
  final bool local;
  final List<PlayerState> players;
  final GameSnapshot? game;
  final double startsIn;
  final double? turnLeft;

  const RoomState({
    required this.code,
    required this.phase,
    required this.cfg,
    required this.host,
    required this.matchNo,
    required this.local,
    required this.players,
    required this.game,
    required this.startsIn,
    required this.turnLeft,
  });

  factory RoomState.fromJson(Map<String, dynamic> j) => RoomState(
        code: (j['code'] ?? '').toString(),
        phase: (j['phase'] ?? 'lobby').toString(),
        cfg: RoomConfig.fromJson(j['cfg'] as Map<String, dynamic>?),
        host: (j['host'] ?? '').toString(),
        matchNo: (j['match_no'] as num?)?.toInt() ?? 1,
        local: j['local'] == true,
        players: ((j['players'] as List?) ?? const [])
            .map((e) => PlayerState.fromJson(e as Map<String, dynamic>))
            .toList(),
        game: j['game'] != null
            ? GameSnapshot.fromJson(j['game'] as Map<String, dynamic>)
            : null,
        startsIn: (j['starts_in'] as num?)?.toDouble() ?? 0.0,
        turnLeft: (j['turn_left'] as num?)?.toDouble(),
      );
}

class LudoGame {
  final int n;
  late final int k;
  final String mode;
  final bool quick;
  final Random _rng;
  final List<String> names;

  late final int seg;
  late final List<int> slots;
  late final int l;
  late final int ringLen;
  late final int laneLen;
  late final int home;
  late final List<int> safeOffsets;

  late List<List<int>> tokens;
  int turn;
  String phase = 'roll'; // "roll" | "move" | "over"
  int? dice;
  int rollId = 0;
  int moveId = 0;
  int sixesRow = 0;
  List<int> legal = [];
  List<int> finished = [];
  Set<int> inactive = {};
  List<int> ranking = [];
  bool over = false;
  LastMove? lastMove;
  List<LogEntry> log = [];
  late List<PlayerStats> stats;

  LudoGame({
    required this.n,
    int? tokensPerPlayer,
    this.mode = 'first',
    this.quick = false,
    int start = 0,
    List<String>? names,
    Random? rng,
  })  : _rng = rng ?? Random.secure(),
        names = names ?? List<String>.generate(n, (i) => 'Player ${i + 1}'),
        turn = start % n {
    if (n < kMinPlayers || n > kMaxPlayers) {
      throw ArgumentError('players must be $kMinPlayers-$kMaxPlayers');
    }
    if (mode != 'first' && mode != 'ranking') {
      throw ArgumentError("mode must be 'first' or 'ranking'");
    }
    k = (tokensPerPlayer != null && tokensPerPlayer >= 1 && tokensPerPlayer <= 4)
        ? tokensPerPlayer
        : defaultTokens(n);

    final isArmBoard = n <= 8;
    final armCount = n <= 4 ? 4 : (n <= 6 ? 6 : (n <= 8 ? 8 : n));
    seg = segmentSize(n);
    slots = boardSlots(n);
    l = seg * armCount;
    ringLen = isArmBoard ? l - 1 : l;
    laneLen = isArmBoard ? 5 : 4;
    home = ringLen + laneLen;
    safeOffsets = [0, (seg * 5) ~/ 8];

    tokens = List.generate(n, (_) => List.filled(k, -1));
    stats = List.generate(n, (_) => PlayerStats());
  }

  int? cell(int seat, int p) {
    if (p >= 0 && p < ringLen) {
      return (slots[seat] * seg + p) % l;
    }
    return null;
  }

  bool isSafe(int c) => safeOffsets.contains(c % seg);

  int? _target(int seat, int token, int rollVal) {
    final p = tokens[seat][token];
    if (p == -1) {
      return (rollVal == 6 || quick) ? 0 : null;
    }
    if (p >= home) return null;
    final t = p + rollVal;
    return t <= home ? t : null;
  }

  List<List<int>> _victims(int seat, int target) {
    if (target >= ringLen) return [];
    final c = cell(seat, target)!;
    if (isSafe(c)) return [];
    final out = <List<int>>[];
    for (int s = 0; s < n; s++) {
      if (s == seat) continue;
      for (int t = 0; t < k; t++) {
        final p = tokens[s][t];
        if (p >= 0 && p < ringLen && cell(s, p) == c) {
          out.add([s, t]);
        }
      }
    }
    return out;
  }

  List<MoveChoice> legalInfo() {
    if (dice == null) return [];
    final seat = turn;
    final rollVal = dice!;
    return legal.map((t) {
      final to = _target(seat, t, rollVal)!;
      return MoveChoice(
        token: t,
        from: tokens[seat][t],
        to: to,
        capture: _victims(seat, to).length,
        home: to == home,
        lane: to >= ringLen && to < home,
        enter: tokens[seat][t] == -1,
      );
    }).toList();
  }

  int? forcedToken() {
    if (legal.isEmpty) return null;
    final positions = legal.map((t) => tokens[turn][t]).toSet();
    if (positions.length == 1) return legal.first;
    return null;
  }

  void _say(int seat, String text) {
    log.add(LogEntry(seat: seat, text: text));
    if (log.length > 40) {
      log = log.sublist(log.length - 40);
    }
  }

  int roll([int? value]) {
    if (over || phase != 'roll') {
      throw RuleError('not time to roll');
    }
    final v = value ?? (_rng.nextInt(6) + 1);
    final seat = turn;
    final name = names[seat];
    final st = stats[seat];
    dice = v;
    rollId += 1;
    st.rolls += 1;
    if (v == 6) {
      st.sixes += 1;
      sixesRow += 1;
    } else {
      sixesRow = 0;
    }
    phase = 'move';
    if (v == 6 && sixesRow >= 3) {
      legal = [];
      sixesRow = 0;
      _say(seat, '$name rolled a third 6 in a row and loses the turn');
      return v;
    }
    legal = [
      for (int t = 0; t < k; t++)
        if (_target(seat, t, v) != null) t,
    ];
    if (legal.isNotEmpty) {
      _say(seat, '$name rolled a $v');
    } else {
      _say(seat, '$name rolled a $v - no move');
    }
    return v;
  }

  void passTurn() {
    if (over || phase != 'move' || legal.isNotEmpty) {
      throw RuleError('cannot pass');
    }
    _advance();
  }

  LastMove move(int token) {
    if (over || phase != 'move' || !legal.contains(token)) {
      throw RuleError('illegal move');
    }
    final seat = turn;
    final rollVal = dice!;
    final name = names[seat];
    final p = tokens[seat][token];
    final target = _target(seat, token, rollVal)!;
    final victims = _victims(seat, target);

    tokens[seat][token] = target;
    for (final v in victims) {
      tokens[v[0]][v[1]] = -1;
      stats[v[0]].captured += 1;
    }
    stats[seat].captures += victims.length;
    stats[seat].moves += 1;
    moveId += 1;
    lastMove = LastMove(
      id: moveId,
      seat: seat,
      token: token,
      from: p,
      to: target,
      roll: rollVal,
      captured: victims,
    );

    if (victims.isNotEmpty) {
      final who = victims.map((v) => names[v[0]]).toSet().toList()..sort();
      _say(seat, '$name captured a token of ${who.join(", ")}!');
    } else if (p == -1) {
      _say(seat, '$name brought a token onto the board');
    } else if (target == home) {
      _say(seat, '$name got a token home');
    }

    legal = [];
    final done = tokens[seat].every((x) => x == home);
    if (done) {
      finished.add(seat);
      _say(seat, '$name has all tokens home - finished #${finished.length}');
      _checkOver();
    }
    if (over) {
      phase = 'over';
      return lastMove!;
    }
    final extra = rollVal == 6 || victims.isNotEmpty || target == home;
    if (extra && !done) {
      phase = 'roll';
    } else {
      _advance();
    }
    return lastMove!;
  }

  void _advance() {
    sixesRow = 0;
    legal = [];
    for (int i = 1; i <= n; i++) {
      final s = (turn + i) % n;
      if (!finished.contains(s) && !inactive.contains(s)) {
        turn = s;
        break;
      }
    }
    phase = 'roll';
  }

  int _progress(int seat) =>
      tokens[seat].fold<int>(0, (acc, p) => acc + max(p, 0));

  void _checkOver() {
    if (mode == 'first') {
      over = finished.isNotEmpty;
    } else {
      over = n - finished.length <= 1;
    }
    if (over) {
      final rest = [
        for (int s = 0; s < n; s++)
          if (!finished.contains(s)) s,
      ]..sort((a, b) => _progress(b).compareTo(_progress(a)));
      ranking = [...finished, ...rest];
      phase = 'over';
    }
  }

  int _threat(int seat, int c) {
    int hits = 0;
    for (int d = 1; d <= 6; d++) {
      final behind = (c - d + l) % l;
      for (int s = 0; s < n; s++) {
        if (s == seat) continue;
        for (final p in tokens[s]) {
          if (p >= 0 && p < ringLen && cell(s, p) == behind) {
            hits++;
          }
        }
      }
    }
    return hits;
  }

  int chooseToken() {
    final seat = turn;
    int best = legal.first;
    double bestScore = double.negativeInfinity;
    for (final t in legal) {
      final p = tokens[seat][t];
      final target = _target(seat, t, dice!)!;
      double score = 0;
      if (target == home) {
        score += 90;
      } else if (target >= ringLen) {
        score += 45;
      } else {
        final c = cell(seat, target)!;
        if (isSafe(c)) {
          score += 25;
        } else {
          score += 100 * _victims(seat, target).length;
          score -= 18 * _threat(seat, c);
        }
      }
      if (p == -1) {
        score += 40;
      } else if (p >= 0 && p < ringLen) {
        final c0 = cell(seat, p)!;
        if (!isSafe(c0) && _threat(seat, c0) > 0) {
          score += 20;
        }
      }
      score += target * 0.2 + _rng.nextDouble() * 0.5;
      if (score > bestScore) {
        bestScore = score;
        best = t;
      }
    }
    return best;
  }

  GameSnapshot snapshot() => GameSnapshot(
        n: n,
        k: k,
        seg: seg,
        l: l,
        ringLen: ringLen,
        slots: List<int>.from(slots),
        home: home,
        lane: laneLen,
        safe: List<int>.from(safeOffsets),
        mode: mode,
        quick: quick,
        turn: turn,
        phase: phase,
        dice: dice,
        rollId: rollId,
        legal: List<int>.from(legal),
        moves: phase == 'move' ? legalInfo() : const [],
        lastMove: lastMove,
        log: log.length > 12 ? log.sublist(log.length - 12) : List.from(log),
        over: over,
      );
}
