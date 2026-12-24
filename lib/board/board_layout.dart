import 'dart:math';
import 'dart:ui';

import '../engine/ludo_game.dart';

class BoardPoint {
  final double x;
  final double y;
  final double angle;
  const BoardPoint(this.x, this.y, [this.angle = 0.0]);
}

enum BoardType { classic, hex, oct }

class BoardLayout {
  final int n;
  final int seg;
  final int k;
  final int l;
  final int ringLen;
  final int laneLen;
  final int home;
  final List<int> slots;
  final double cr;
  final double tr;
  final double spacing;
  final List<BoardPoint> ring;
  final List<List<BoardPoint>> lane;
  final List<List<BoardPoint>> hub;
  final List<List<BoardPoint>> yard;
  final List<BoardPoint> yardCenter;
  final List<double> laneAngle;
  final List<Color> colors;
  final List<Color> ink;
  final List<String> names;
  final BoardType boardType;
  final double viewSize;

  // Hex & Oct extra geometry
  final List<double> armAngle;
  final List<Color> armColors;
  final List<String> armNames;
  final List<Color> starColors;
  final List<BoardPoint> allYardCenter;
  final List<List<BoardPoint>> allYard;
  final double innerR;
  final double hubR;
  final double rArmOut;
  final double rOct;
  final double rOctIn;
  final double cellW;
  final double cellH;
  final double yardR;

  const BoardLayout({
    required this.n,
    required this.seg,
    required this.k,
    required this.l,
    required this.ringLen,
    required this.laneLen,
    required this.home,
    required this.slots,
    required this.cr,
    required this.tr,
    required this.spacing,
    required this.ring,
    required this.lane,
    required this.hub,
    required this.yard,
    required this.yardCenter,
    required this.laneAngle,
    required this.colors,
    required this.ink,
    required this.names,
    required this.boardType,
    required this.viewSize,
    this.armAngle = const [],
    this.armColors = const [],
    this.armNames = const [],
    this.starColors = const [],
    this.allYardCenter = const [],
    this.allYard = const [],
    this.innerR = 0,
    this.hubR = 0,
    this.rArmOut = 0,
    this.rOct = 0,
    this.rOctIn = 0,
    this.cellW = 0,
    this.cellH = 0,
    this.yardR = 0,
  });

  BoardPoint tokenXY(int seat, int p, int t) {
    if (p < 0) return yard[seat][t];
    if (p < ringLen) return ring[(slots[seat] * seg + p) % l];
    if (p < home) return lane[seat][p - ringLen];
    return hub[seat][t];
  }

  static BoardLayout build(GameSnapshot g) {
    if (g.n <= 4) {
      return _buildClassic(g.n, g.seg, g.k, g.slots);
    } else if (g.n <= 6) {
      return _buildHex(g.n, g.seg, g.k, g.slots);
    } else {
      return _buildOct(g.n, g.seg, g.k, g.slots);
    }
  }

  // ========================= CLASSIC 4-ARM (2-4 players) =========================
  static const double classicCell = 60.0;

  static BoardPoint classicCxy(double row, double col) =>
      BoardPoint((col - 7) * classicCell, (row - 7) * classicCell);

  static const List<List<int>> classicRg = [
    [6, 1], [6, 2], [6, 3], [6, 4], [6, 5],
    [5, 6], [4, 6], [3, 6], [2, 6], [1, 6], [0, 6],
    [0, 7],
    [0, 8], [1, 8], [2, 8], [3, 8], [4, 8], [5, 8],
    [6, 9], [6, 10], [6, 11], [6, 12], [6, 13], [6, 14],
    [7, 14],
    [8, 14], [8, 13], [8, 12], [8, 11], [8, 10], [8, 9],
    [9, 8], [10, 8], [11, 8], [12, 8], [13, 8], [14, 8],
    [14, 7],
    [14, 6], [13, 6], [12, 6], [11, 6], [10, 6], [9, 6],
    [8, 5], [8, 4], [8, 3], [8, 2], [8, 1], [8, 0],
    [7, 0],
    [6, 0],
  ];

  static const List<List<List<int>>> classicLg = [
    [[7, 1], [7, 2], [7, 3], [7, 4], [7, 5]],
    [[1, 7], [2, 7], [3, 7], [4, 7], [5, 7]],
    [[7, 13], [7, 12], [7, 11], [7, 10], [7, 9]],
    [[13, 7], [12, 7], [11, 7], [10, 7], [9, 7]],
  ];

  static const List<Color> classicColors = [
    Color(0xFF16A34A), // Green
    Color(0xFFFACC15), // Yellow
    Color(0xFF2563EB), // Blue
    Color(0xFFEF4444), // Red
  ];
  static const List<Color> classicInk = [
    Color(0xFFFFFFFF),
    Color(0xFF2B2100),
    Color(0xFFFFFFFF),
    Color(0xFFFFFFFF),
  ];
  static const List<String> classicNames = ['Green', 'Yellow', 'Blue', 'Red'];

  static List<List<double>> classicYardSlots(int k) {
    switch (k) {
      case 1:
        return [[0, 0]];
      case 2:
        return [[-48, 0], [48, 0]];
      case 3:
        return [[-48, -34], [48, -34], [0, 34]];
      default:
        return [[-48, -48], [48, -48], [-48, 48], [48, 48]];
    }
  }

  static BoardLayout _buildClassic(int n, int seg, int k, List<int> rawSlots) {
    final activeSlots = rawSlots.length == n ? rawSlots : boardSlots(n);
    final l = seg * 4;
    const ringLen = 51;
    const laneLen = 5;
    final home = ringLen + laneLen;
    final ring = classicRg.map((rc) => classicCxy(rc[0].toDouble(), rc[1].toDouble())).toList();
    const ycGrid = [[2.5, 2.5], [2.5, 11.5], [11.5, 11.5], [11.5, 2.5]];

    final lane = <List<BoardPoint>>[];
    final hub = <List<BoardPoint>>[];
    final yard = <List<BoardPoint>>[];
    final yardCenter = <BoardPoint>[];
    final laneAngle = <double>[];
    final colors = <Color>[];
    final ink = <Color>[];
    final names = <String>[];
    final ySlots = classicYardSlots(k);

    for (int s = 0; s < n; s++) {
      final slot = activeSlots[s];
      lane.add(classicLg[slot]
          .map((rc) => classicCxy(rc[0].toDouble(), rc[1].toDouble()))
          .toList());
      final le = classicCxy(
          classicLg[slot][laneLen - 1][0].toDouble(),
          classicLg[slot][laneLen - 1][1].toDouble());
      final la = atan2(le.y, le.x);
      laneAngle.add(la);
      hub.add(List.generate(
          k,
          (t) => BoardPoint(
              cos(la) * (38 + t * 10), sin(la) * (38 + t * 10))));
      final yc = classicCxy(ycGrid[slot][0], ycGrid[slot][1]);
      yardCenter.add(yc);
      yard.add(ySlots
          .map((d) => BoardPoint(yc.x + d[0], yc.y + d[1]))
          .toList());
      colors.add(classicColors[slot]);
      ink.add(classicInk[slot]);
      names.add(classicNames[slot]);
    }

    return BoardLayout(
      n: n,
      seg: seg,
      k: k,
      l: l,
      ringLen: ringLen,
      laneLen: laneLen,
      home: home,
      slots: activeSlots,
      cr: 24,
      tr: 18,
      spacing: classicCell,
      ring: ring,
      lane: lane,
      hub: hub,
      yard: yard,
      yardCenter: yardCenter,
      laneAngle: laneAngle,
      colors: colors,
      ink: ink,
      names: names,
      boardType: BoardType.classic,
      viewSize: 920,
      armColors: classicColors,
      armNames: classicNames,
    );
  }

  // ========================= HEXAGONAL 6-ARM (5-6 players) =========================
  static List<List<double>> _hexHubSlots(int k) {
    switch (k) {
      case 1:
        return [[66, 0]];
      case 2:
        return [[66, -15], [66, 15]];
      case 3:
        return [[56, 0], [78, -16], [78, 16]];
      default:
        return [[56, -12], [56, 12], [80, -18], [80, 18]];
    }
  }

  static List<List<double>> _hexYardOffsets(int k) {
    switch (k) {
      case 1:
        return [[0, 0]];
      case 2:
        return [[-26, 0], [26, 0]];
      case 3:
        return [[-26, -22], [26, -22], [0, 24]];
      default:
        return [[-26, -26], [26, -26], [-26, 26], [26, 26]];
    }
  }

  static BoardLayout _buildHex(int n, int seg, int k, List<int> rawSlots) {
    final activeSlots =
        rawSlots.length == n ? rawSlots : List<int>.generate(n, (i) => i);
    final l = seg * 6;
    final ringLen = l - 1;
    const laneLen = 5;
    final home = ringLen + laneLen;
    const w = 38.0;
    const h = 51.0;
    const hubR = 3 * w;
    final innerR = hubR * sqrt(3) / 2;
    final rArmOut = innerR + 6 * h;
    const yardDist = 286.0;
    const yardR = 76.0;

    final armAngle = List<double>.generate(6, (a) => (a * pi) / 3 - pi / 2);
    const armColors = [
      Color(0xFFA8209D),
      Color(0xFF16A34A),
      Color(0xFFEF4444),
      Color(0xFF2563EB),
      Color(0xFF5B3CC4),
      Color(0xFF84A814),
    ];
    const armInk = [
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
    ];
    const armNames = ['Purple', 'Green', 'Red', 'Blue', 'Indigo', 'Lime'];
    const starColors = [
      Color(0xFF84A814),
      Color(0xFFA8209D),
      Color(0xFF16A34A),
      Color(0xFFEF4444),
      Color(0xFF2563EB),
      Color(0xFF5B3CC4),
    ];

    BoardPoint cellXY(double theta, int row, int col) {
      final dx = cos(theta), dy = sin(theta);
      final px = -dy, py = dx;
      final r = innerR + (6 - row + 0.5) * h;
      return BoardPoint(r * dx + col * w * px, r * dy + col * w * py, theta);
    }

    final ring = <BoardPoint>[];
    for (int a = 0; a < 6; a++) {
      final t0 = armAngle[a], t1 = armAngle[(a + 1) % 6];
      for (final row in [2, 3, 4, 5, 6]) {
        ring.add(cellXY(t0, row, 1));
      }
      for (final row in [6, 5, 4, 3, 2]) {
        ring.add(cellXY(t1, row, -1));
      }
      for (final col in [-1, 0, 1]) {
        ring.add(cellXY(t1, 1, col));
      }
    }

    final allYardCenter = <BoardPoint>[];
    for (int a = 0; a < 6; a++) {
      final ya = armAngle[a] + pi / 6;
      allYardCenter.add(BoardPoint(yardDist * cos(ya), yardDist * sin(ya)));
    }

    final lane = <List<BoardPoint>>[];
    final hub = <List<BoardPoint>>[];
    final yard = <List<BoardPoint>>[];
    final yardCenter = <BoardPoint>[];
    final laneAngle = <double>[];
    final colors = <Color>[];
    final ink = <Color>[];
    final names = <String>[];
    final holeOffsets = _hexYardOffsets(k);
    final hubSlots = _hexHubSlots(k);

    for (int s = 0; s < n; s++) {
      final a = activeSlots[s];
      final theta = armAngle[a];
      final dx = cos(theta), dy = sin(theta);
      final px = -dy, py = dx;
      laneAngle.add(theta);
      lane.add([2, 3, 4, 5, 6].map((row) => cellXY(theta, row, 0)).toList());
      hub.add(hubSlots
          .map((rp) => BoardPoint(rp[0] * dx + rp[1] * px, rp[0] * dy + rp[1] * py))
          .toList());
      final yc = allYardCenter[a];
      yardCenter.add(yc);
      yard.add(holeOffsets
          .map((o) => BoardPoint(yc.x + o[0], yc.y + o[1]))
          .toList());
      colors.add(armColors[a]);
      ink.add(armInk[a]);
      names.add(armNames[a]);
    }

    return BoardLayout(
      n: n,
      seg: seg,
      k: k,
      l: l,
      ringLen: ringLen,
      laneLen: laneLen,
      home: home,
      slots: activeSlots,
      cr: 18,
      tr: 14,
      spacing: h,
      ring: ring,
      lane: lane,
      hub: hub,
      yard: yard,
      yardCenter: yardCenter,
      laneAngle: laneAngle,
      colors: colors,
      ink: ink,
      names: names,
      boardType: BoardType.hex,
      viewSize: 848,
      armAngle: armAngle,
      armColors: armColors,
      armNames: armNames,
      starColors: starColors,
      allYardCenter: allYardCenter,
      innerR: innerR,
      hubR: hubR,
      rArmOut: rArmOut,
      cellW: w,
      cellH: h,
      yardR: yardR,
    );
  }

  // ========================= OCTAGONAL 8-ARM (7-8 players) =========================
  static List<List<double>> _octHubSlots(int k) {
    switch (k) {
      case 1:
        return [[82, 0]];
      case 2:
        return [[86, -15], [86, 15]];
      case 3:
        return [[72, 0], [102, -18], [102, 18]];
      default:
        return [[74, -14], [74, 14], [104, -21], [104, 21]];
    }
  }

  static List<List<double>> _octYardOffsets(int k) {
    switch (k) {
      case 1:
        return [[0, 0]];
      case 2:
        return [[-24, 0], [24, 0]];
      case 3:
        return [[-24, -20], [24, -20], [0, 22]];
      default:
        return [[-25, -25], [25, -25], [-25, 25], [25, 25]];
    }
  }

  static BoardLayout _buildOct(int n, int seg, int k, List<int> rawSlots) {
    final activeSlots =
        rawSlots.length == n ? rawSlots : List<int>.generate(n, (i) => i);
    final l = seg * 8;
    final ringLen = l - 1;
    const laneLen = 5;
    final home = ringLen + laneLen;
    const rOct = 492.0;
    const border = 16.0;
    const w = 36.0;
    const h = 50.0;
    final innerR = (1.5 * w) / tan(pi / 8);
    final hubR = innerR / cos(pi / 8);
    final rOctIn = rOct - border / cos(pi / 8);
    const yardDist = 348.0;

    final armAngle = List<double>.generate(8, (a) => (a * pi) / 4 - pi / 2);
    const armColors = [
      Color(0xFFE5484D),
      Color(0xFFF97316),
      Color(0xFFF5B301),
      Color(0xFF9333EA),
      Color(0xFFEC4899),
      Color(0xFF06B6D4),
      Color(0xFF2563EB),
      Color(0xFF16A34A),
    ];
    const armInk = [
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFF2B2100),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0xFF00323D),
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
    ];
    const armNames = [
      'Red', 'Orange', 'Yellow', 'Purple', 'Pink', 'Cyan', 'Blue', 'Green'
    ];

    BoardPoint cellXY(double theta, int row, int col) {
      final dx = cos(theta), dy = sin(theta);
      final px = -dy, py = dx;
      final r = innerR + (6 - row + 0.5) * h;
      return BoardPoint(r * dx + col * w * px, r * dy + col * w * py, theta);
    }

    final ring = <BoardPoint>[];
    for (int a = 0; a < 8; a++) {
      final t0 = armAngle[a], t1 = armAngle[(a + 1) % 8];
      for (final row in [2, 3, 4, 5, 6]) {
        ring.add(cellXY(t0, row, 1));
      }
      for (final row in [6, 5, 4, 3, 2]) {
        ring.add(cellXY(t1, row, -1));
      }
      for (final col in [-1, 0, 1]) {
        ring.add(cellXY(t1, 1, col));
      }
    }

    final allYardCenter = <BoardPoint>[];
    final allYard = <List<BoardPoint>>[];
    final holeOffsets = _octYardOffsets(k);
    for (int a = 0; a < 8; a++) {
      final ya = armAngle[a] + pi / 8;
      final yc = BoardPoint(yardDist * cos(ya), yardDist * sin(ya));
      allYardCenter.add(yc);
      final cosY = cos(ya), sinY = sin(ya);
      allYard.add(holeOffsets
          .map((o) => BoardPoint(
              yc.x + o[0] * cosY - o[1] * sinY,
              yc.y + o[0] * sinY + o[1] * cosY))
          .toList());
    }

    final lane = <List<BoardPoint>>[];
    final hub = <List<BoardPoint>>[];
    final yard = <List<BoardPoint>>[];
    final yardCenter = <BoardPoint>[];
    final laneAngle = <double>[];
    final colors = <Color>[];
    final ink = <Color>[];
    final names = <String>[];
    final hubSlots = _octHubSlots(k);

    for (int s = 0; s < n; s++) {
      final a = activeSlots[s];
      final theta = armAngle[a];
      final dx = cos(theta), dy = sin(theta);
      final px = -dy, py = dx;
      laneAngle.add(theta);
      lane.add([2, 3, 4, 5, 6].map((row) => cellXY(theta, row, 0)).toList());
      hub.add(hubSlots
          .map((rp) => BoardPoint(rp[0] * dx + rp[1] * px, rp[0] * dy + rp[1] * py))
          .toList());
      yardCenter.add(allYardCenter[a]);
      yard.add(allYard[a]);
      colors.add(armColors[a]);
      ink.add(armInk[a]);
      names.add(armNames[a]);
    }

    return BoardLayout(
      n: n,
      seg: seg,
      k: k,
      l: l,
      ringLen: ringLen,
      laneLen: laneLen,
      home: home,
      slots: activeSlots,
      cr: 17,
      tr: 13.5,
      spacing: h,
      ring: ring,
      lane: lane,
      hub: hub,
      yard: yard,
      yardCenter: yardCenter,
      laneAngle: laneAngle,
      colors: colors,
      ink: ink,
      names: names,
      boardType: BoardType.oct,
      viewSize: 996,
      armAngle: armAngle,
      armColors: armColors,
      armNames: armNames,
      allYardCenter: allYardCenter,
      allYard: allYard,
      innerR: innerR,
      hubR: hubR,
      rOct: rOct,
      rOctIn: rOctIn,
      cellW: w,
      cellH: h,
    );
  }
}
