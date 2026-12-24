import 'dart:math';

import 'package:flutter/material.dart';

import '../engine/ludo_game.dart';
import 'board_layout.dart';

class LudoBoardWidget extends StatefulWidget {
  final RoomState room;
  final int mySeat;
  final bool canAct;
  final void Function(int token) onTapToken;

  const LudoBoardWidget({
    super.key,
    required this.room,
    required this.mySeat,
    required this.canAct,
    required this.onTapToken,
  });

  @override
  State<LudoBoardWidget> createState() => _LudoBoardWidgetState();
}

class _LudoBoardWidgetState extends State<LudoBoardWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  List<_TokenRenderPos> _computeTokenPositions(BoardLayout b, RoomState room) {
    final g = room.game!;
    // Group tokens that share the exact same board coordinate to fan them out
    final groups = <String, List<_TokenRef>>{};
    for (int s = 0; s < g.n; s++) {
      final toks = room.players[s].tokens;
      for (int t = 0; t < toks.length; t++) {
        final p = toks[t];
        final pt = b.tokenXY(s, p, t);
        final key = p < 0
            ? 'y_${s}_$t'
            : (p >= g.home
                ? 'h_${s}_$t'
                : '${pt.x.round()}_${pt.y.round()}');
        groups.putIfAbsent(key, () => []).add(_TokenRef(s, t, p, pt));
      }
    }

    final result = <_TokenRenderPos>[];
    for (final list in groups.values) {
      if (list.length == 1) {
        final item = list.first;
        result.add(_TokenRenderPos(
          seat: item.seat,
          token: item.token,
          progress: item.progress,
          x: item.pt.x,
          y: item.pt.y,
          scale: 1.0,
        ));
      } else {
        final scale = list.length <= 2 ? 0.82 : 0.7;
        final spread = b.tr * 0.65;
        for (int i = 0; i < list.length; i++) {
          final item = list[i];
          final a = (2 * pi * i) / list.length;
          result.add(_TokenRenderPos(
            seat: item.seat,
            token: item.token,
            progress: item.progress,
            x: item.pt.x + cos(a) * spread,
            y: item.pt.y + sin(a) * spread,
            scale: scale,
          ));
        }
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.room.game;
    if (g == null) return const SizedBox.shrink();
    final layout = BoardLayout.build(g);
    final tokens = _computeTokenPositions(layout, widget.room);

    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest.shortestSide;
          final scale = size / layout.viewSize;
          final half = layout.viewSize / 2;

          return GestureDetector(
            onTapUp: (details) {
              if (!widget.canAct || g.phase != 'move') return;
              final local = details.localPosition;
              final bx = local.dx / scale - half;
              final by = local.dy / scale - half;

              int? bestToken;
              double bestDist = double.infinity;
              final hitRadius = layout.tr * 2.2;
              for (final tp in tokens) {
                if (tp.seat != g.turn || !g.legal.contains(tp.token)) continue;
                final d = hypot(bx - tp.x, by - tp.y);
                if (d <= hitRadius && d < bestDist) {
                  bestDist = d;
                  bestToken = tp.token;
                }
              }
              if (bestToken != null) {
                widget.onTapToken(bestToken);
              }
            },
            child: AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (context, _) {
                return CustomPaint(
                  size: Size(size, size),
                  painter: _LudoBoardPainter(
                    layout: layout,
                    room: widget.room,
                    tokens: tokens,
                    canAct: widget.canAct,
                    pulse: _pulseCtrl.value,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  double hypot(double dx, double dy) => sqrt(dx * dx + dy * dy);
}

class _TokenRef {
  final int seat;
  final int token;
  final int progress;
  final BoardPoint pt;
  _TokenRef(this.seat, this.token, this.progress, this.pt);
}

class _TokenRenderPos {
  final int seat;
  final int token;
  final int progress;
  final double x;
  final double y;
  final double scale;
  _TokenRenderPos({
    required this.seat,
    required this.token,
    required this.progress,
    required this.x,
    required this.y,
    required this.scale,
  });
}

class _LudoBoardPainter extends CustomPainter {
  final BoardLayout layout;
  final RoomState room;
  final List<_TokenRenderPos> tokens;
  final bool canAct;
  final double pulse;

  _LudoBoardPainter({
    required this.layout,
    required this.room,
    required this.tokens,
    required this.canAct,
    required this.pulse,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final g = room.game!;
    final scale = size.shortestSide / layout.viewSize;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(scale, scale);

    switch (layout.boardType) {
      case BoardType.classic:
        _paintClassic(canvas, g);
        break;
      case BoardType.hex:
        _paintHex(canvas, g);
        break;
      case BoardType.oct:
        _paintOct(canvas, g);
        break;
    }

    _paintTokens(canvas, g);
    canvas.restore();
  }

  void _paintClassic(Canvas canvas, GameSnapshot g) {
    const c = BoardLayout.classicCell;
    const h = 7.5 * c; // 450
    const aW = 3 * c; // 180
    const yS = 6 * c; // 360
    final safeOff = g.safe;
    final strokeDark = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    // Outer board frame
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-h - 8, -h - 8, 2 * h + 16, 2 * h + 16),
        const Radius.circular(14),
      ),
      Paint()..color = Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-h - 8, -h - 8, 2 * h + 16, 2 * h + 16),
        const Radius.circular(14),
      ),
      Paint()
        ..color = const Color(0xFF1E293B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );

    // 4 yards
    const yardCorners = [
      Offset(-h, -h),
      Offset(aW / 2, -h),
      Offset(aW / 2, aW / 2),
      Offset(-h, aW / 2),
    ];
    const ycGrid = [
      [2.5, 2.5],
      [2.5, 11.5],
      [11.5, 11.5],
      [11.5, 2.5],
    ];
    final emptySlots = BoardLayout.classicYardSlots(layout.k);

    for (int corner = 0; corner < 4; corner++) {
      final seat = layout.slots.indexOf(corner);
      final origin = yardCorners[corner];
      final col = BoardLayout.classicColors[corner];
      final active = seat >= 0;
      final isTurn = active && g.turn == seat && !g.over;

      canvas.save();
      if (!active) {
        canvas.saveLayer(
          Rect.fromLTWH(origin.dx, origin.dy, yS, yS),
          Paint()..color = Colors.white.withValues(alpha: 0.42),
        );
      }

      final outerRect = Rect.fromLTWH(origin.dx, origin.dy, yS, yS);
      canvas.drawRect(outerRect, Paint()..color = col);
      canvas.drawRect(
        outerRect,
        Paint()
          ..color = isTurn ? Colors.white : const Color(0xFF1E293B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isTurn ? 5.5 : 2.5,
      );

      const ins = 54.0;
      final innerRect = Rect.fromLTWH(
        origin.dx + ins,
        origin.dy + ins,
        yS - 2 * ins,
        yS - 2 * ins,
      );
      canvas.drawRect(innerRect, Paint()..color = Colors.white);
      canvas.drawRect(innerRect, strokeDark);

      final yc = active
          ? layout.yardCenter[seat]
          : BoardLayout.classicCxy(ycGrid[corner][0], ycGrid[corner][1]);

      if (active) {
        for (final q in layout.yard[seat]) {
          canvas.drawCircle(
            Offset(q.x, q.y),
            layout.tr + 6,
            Paint()..color = col,
          );
          canvas.drawCircle(Offset(q.x, q.y), layout.tr + 6, strokeDark);
        }
        // Name badge
        final nm = room.players[seat].name;
        final badgeRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(yc.x, yc.y + yS / 2 - 15),
            width: 132,
            height: 22,
          ),
          const Radius.circular(11),
        );
        canvas.drawRRect(
          badgeRect,
          Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.85),
        );
        _drawText(
          canvas,
          nm.length > 14 ? '${nm.substring(0, 13)}…' : nm,
          Offset(yc.x, yc.y + yS / 2 - 15),
          13,
          Colors.white,
          FontWeight.w800,
        );
      } else {
        for (final d in emptySlots) {
          canvas.drawCircle(
            Offset(yc.x + d[0], yc.y + d[1]),
            layout.tr + 6,
            Paint()..color = col,
          );
          canvas.drawCircle(
            Offset(yc.x + d[0], yc.y + d[1]),
            layout.tr + 6,
            strokeDark,
          );
        }
      }

      if (!active) {
        canvas.restore();
      }
      canvas.restore();
    }

    // Home lanes
    for (int corner = 0; corner < 4; corner++) {
      final col = BoardLayout.classicColors[corner];
      for (int j = 0; j < layout.laneLen; j++) {
        final pt = BoardLayout.classicCxy(
          BoardLayout.classicLg[corner][j][0].toDouble(),
          BoardLayout.classicLg[corner][j][1].toDouble(),
        );
        final rect = Rect.fromCenter(center: Offset(pt.x, pt.y), width: c, height: c);
        canvas.drawRect(rect, Paint()..color = col);
        canvas.drawRect(rect, strokeDark..strokeWidth = 1.5);
      }
    }

    // Ring cells
    for (int idx = 0; idx < layout.l; idx++) {
      final pt = layout.ring[idx];
      final owner = idx % layout.seg == 0 ? idx ~/ layout.seg : -1;
      final isSafe = safeOff.contains(idx % layout.seg);
      final isStart = owner >= 0;
      final rect = Rect.fromCenter(center: Offset(pt.x, pt.y), width: c, height: c);
      canvas.drawRect(
        rect,
        Paint()..color = isStart ? BoardLayout.classicColors[owner] : Colors.white,
      );
      canvas.drawRect(rect, strokeDark..strokeWidth = 1.5);
      if (isSafe && !isStart) {
        _drawText(canvas, '☆', Offset(pt.x, pt.y), 24, const Color(0xFF1E293B),
            FontWeight.w700);
      }
    }

    // Entry tip cells (white)
    const tipCells = [
      [7, 0],
      [0, 7],
      [7, 14],
      [14, 7],
    ];
    for (int corner = 0; corner < 4; corner++) {
      final pt = BoardLayout.classicCxy(
        tipCells[corner][0].toDouble(),
        tipCells[corner][1].toDouble(),
      );
      final rect = Rect.fromCenter(center: Offset(pt.x, pt.y), width: c, height: c);
      canvas.drawRect(rect, Paint()..color = Colors.white);
      canvas.drawRect(rect, strokeDark..strokeWidth = 1.5);
      _drawText(
        canvas,
        ['→', '↓', '←', '↑'][corner],
        Offset(pt.x, pt.y),
        24,
        BoardLayout.classicColors[corner],
        FontWeight.w900,
      );
    }

    // Center hub triangles
    const ch = aW / 2;
    final triPoints = [
      [const Offset(-ch, -ch), const Offset(-ch, ch), Offset.zero],
      [const Offset(-ch, -ch), const Offset(ch, -ch), Offset.zero],
      [const Offset(ch, -ch), const Offset(ch, ch), Offset.zero],
      [const Offset(-ch, ch), const Offset(ch, ch), Offset.zero],
    ];
    for (int corner = 0; corner < 4; corner++) {
      final path = Path()..addPolygon(triPoints[corner], true);
      canvas.drawPath(path, Paint()..color = BoardLayout.classicColors[corner]);
      canvas.drawPath(path, strokeDark..strokeWidth = 2.2);
    }
  }

  void _paintHex(Canvas canvas, GameSnapshot g) {
    final w = layout.cellW;
    final h = layout.cellH;
    final innerR = layout.innerR;
    final hubR = layout.hubR;
    final rArmOut = layout.rArmOut;
    final yardR = layout.yardR;
    final emptyOffsets = _hexYardOffsets(layout.k);

    final strokeDark = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    // 1. Six wedge yards
    for (int a = 0; a < 6; a++) {
      final seat = layout.slots.indexOf(a);
      final t0 = layout.armAngle[a];
      final t1 = layout.armAngle[(a + 1) % 6];
      final ya = t0 + pi / 6;
      final col = layout.armColors[a];
      final active = seat >= 0;
      final isTurn = active && g.turn == seat && !g.over;

      final hubPt = Offset(hubR * cos(ya), hubR * sin(ya));
      final p0 = Offset(
        rArmOut * cos(t0) - 1.5 * w * sin(t0),
        rArmOut * sin(t0) + 1.5 * w * cos(t0),
      );
      final p1 = Offset(
        rArmOut * cos(t1) + 1.5 * w * sin(t1),
        rArmOut * sin(t1) - 1.5 * w * cos(t1),
      );
      final yc = layout.allYardCenter[a];

      canvas.save();
      if (!active) {
        canvas.saveLayer(
          const Rect.fromLTWH(-430, -430, 860, 860),
          Paint()..color = Colors.white.withValues(alpha: 0.4),
        );
      }

      final tri = Path()..addPolygon([hubPt, p0, p1], true);
      canvas.drawPath(tri, Paint()..color = col);
      canvas.drawPath(
        tri,
        Paint()
          ..color = isTurn ? Colors.white : const Color(0xFF1E293B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isTurn ? 5 : 2.5,
      );

      canvas.drawCircle(Offset(yc.x, yc.y), yardR, Paint()..color = col);
      canvas.drawCircle(Offset(yc.x, yc.y), yardR, strokeDark);

      final holes = active
          ? layout.yard[seat]
          : emptyOffsets
              .map((o) => BoardPoint(yc.x + o[0], yc.y + o[1]))
              .toList();
      for (final q in holes) {
        canvas.drawCircle(
          Offset(q.x, q.y),
          layout.tr + 5,
          Paint()..color = Colors.white,
        );
        canvas.drawCircle(Offset(q.x, q.y), layout.tr + 5, strokeDark);
      }

      if (active) {
        final nm = room.players[seat].name;
        final midX = (p0.dx + p1.dx) / 2;
        final midY = (p0.dy + p1.dy) / 2;
        final badgeRect = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(midX, midY), width: 120, height: 24),
          const Radius.circular(8),
        );
        canvas.drawRRect(
          badgeRect,
          Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.85),
        );
        _drawText(
          canvas,
          nm.length > 12 ? '${nm.substring(0, 11)}…' : nm,
          Offset(midX, midY),
          13,
          Colors.white,
          FontWeight.w800,
        );
      }

      if (!active) canvas.restore();
      canvas.restore();
    }

    // 2. Center hex hub
    for (int a = 0; a < 6; a++) {
      final theta = layout.armAngle[a];
      final p1 = Offset(hubR * cos(theta - pi / 6), hubR * sin(theta - pi / 6));
      final p2 = Offset(hubR * cos(theta + pi / 6), hubR * sin(theta + pi / 6));
      final path = Path()..addPolygon([Offset.zero, p1, p2], true);
      canvas.drawPath(path, Paint()..color = layout.armColors[a]);
      canvas.drawPath(path, strokeDark);
    }
    final innerHex = Path()
      ..addPolygon(
        List.generate(6, (i) {
          final a = (i * pi) / 3 + pi / 6;
          return Offset(52 * cos(a), 52 * sin(a));
        }),
        true,
      );
    canvas.drawPath(innerHex, Paint()..color = const Color(0xFF3B0764));
    canvas.drawPath(innerHex, strokeDark);

    // 3. Six arms
    for (int a = 0; a < 6; a++) {
      final theta = layout.armAngle[a];
      final col = layout.armColors[a];
      final starCol = layout.starColors[a];

      canvas.save();
      canvas.rotate(theta - pi / 2);
      for (int row = 1; row <= 6; row++) {
        final y = innerR + (6 - row) * h;
        final cy = y + h * 0.5;

        // Right col (-1.5 * w)
        final rRect = Rect.fromLTWH(-1.5 * w, y, w, h);
        final isStart = row == 2;
        canvas.drawRect(
          rRect,
          Paint()..color = isStart ? col.withValues(alpha: 0.35) : Colors.white,
        );
        canvas.drawRect(rRect, strokeDark..strokeWidth = 1.5);
        if (isStart) {
          _drawText(canvas, '★', Offset(-w, cy), 22, col, FontWeight.w900);
        }

        // Center col (-0.5 * w)
        final cRect = Rect.fromLTWH(-0.5 * w, y, w, h);
        canvas.drawRect(
          cRect,
          Paint()..color = row == 1 ? Colors.white : col,
        );
        canvas.drawRect(cRect, strokeDark..strokeWidth = 1.5);

        // Left col (+0.5 * w)
        final lRect = Rect.fromLTWH(0.5 * w, y, w, h);
        canvas.drawRect(lRect, Paint()..color = Colors.white);
        canvas.drawRect(lRect, strokeDark..strokeWidth = 1.5);
        if (row == 3) {
          _drawText(canvas, '★', Offset(w, cy), 24, starCol, FontWeight.w900);
        }
      }
      canvas.restore();
    }
  }

  void _paintOct(Canvas canvas, GameSnapshot g) {
    final w = layout.cellW;
    final h = layout.cellH;
    final innerR = layout.innerR;
    final hubR = layout.hubR;
    final rOct = layout.rOct;
    final rOctIn = layout.rOctIn;
    final rEdgeIn = rOctIn * cos(pi / 8);

    final strokeDark = Paint()
      ..color = const Color(0xFF1E293B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    // 1. Outer octagon backdrop
    final octPath = Path()
      ..addPolygon(
        List.generate(8, (i) {
          final a = layout.armAngle[i] + pi / 8;
          return Offset(rOct * cos(a), rOct * sin(a));
        }),
        true,
      );
    canvas.drawPath(octPath, Paint()..color = const Color(0xFF1E293B));

    // 2. Eight wedge yards
    for (int a = 0; a < 8; a++) {
      final t0 = layout.armAngle[a];
      final t1 = layout.armAngle[(a + 1) % 8];
      final ya = t0 + pi / 8;
      final col = layout.armColors[a];
      final seat = layout.slots.indexOf(a);
      final active = seat >= 0;
      final isTurn = active && g.turn == seat && !g.over;

      final pIn = Offset(hubR * cos(ya), hubR * sin(ya));
      final p0 = Offset(
        rEdgeIn * cos(t0) - 1.5 * w * sin(t0),
        rEdgeIn * sin(t0) + 1.5 * w * cos(t0),
      );
      final pV = Offset(rOctIn * cos(ya), rOctIn * sin(ya));
      final p1 = Offset(
        rEdgeIn * cos(t1) + 1.5 * w * sin(t1),
        rEdgeIn * sin(t1) - 1.5 * w * cos(t1),
      );

      canvas.save();
      if (!active) {
        canvas.saveLayer(
          const Rect.fromLTWH(-500, -500, 1000, 1000),
          Paint()..color = Colors.white.withValues(alpha: 0.4),
        );
      }

      final wedge = Path()..addPolygon([pIn, p0, pV, p1], true);
      canvas.drawPath(wedge, Paint()..color = col);
      canvas.drawPath(
        wedge,
        Paint()
          ..color = isTurn ? Colors.white : const Color(0xFF1E293B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isTurn ? 4.5 : 2.0,
      );

      final sz = layout.tr * 2 + 12;
      for (final q in layout.allYard[a]) {
        final r = Rect.fromCenter(center: Offset(q.x, q.y), width: sz, height: sz);
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(6)),
          Paint()..color = Colors.white.withValues(alpha: 0.72),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(6)),
          strokeDark,
        );
      }

      if (active) {
        final nm = room.players[seat].name;
        final yc = layout.allYardCenter[a];
        final badge = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(yc.x, yc.y + 52), width: 108, height: 22),
          const Radius.circular(8),
        );
        canvas.drawRRect(
          badge,
          Paint()..color = const Color(0xFF0F172A).withValues(alpha: 0.85),
        );
        _drawText(
          canvas,
          nm.length > 11 ? '${nm.substring(0, 10)}…' : nm,
          Offset(yc.x, yc.y + 52),
          12,
          Colors.white,
          FontWeight.w800,
        );
      }

      if (!active) canvas.restore();
      canvas.restore();
    }

    // 3. Center octagon hub
    for (int a = 0; a < 8; a++) {
      final theta = layout.armAngle[a];
      final p1 = Offset(hubR * cos(theta - pi / 8), hubR * sin(theta - pi / 8));
      final p2 = Offset(hubR * cos(theta + pi / 8), hubR * sin(theta + pi / 8));
      final tri = Path()..addPolygon([Offset.zero, p1, p2], true);
      canvas.drawPath(tri, Paint()..color = layout.armColors[a]);
      canvas.drawPath(tri, strokeDark);
    }

    // 4. Eight arms
    for (int a = 0; a < 8; a++) {
      final theta = layout.armAngle[a];
      final col = layout.armColors[a];
      canvas.save();
      canvas.rotate(theta - pi / 2);
      for (int row = 1; row <= 6; row++) {
        final y = innerR + (6 - row) * h;
        final cy = y + h * 0.5;

        final rRect = Rect.fromLTWH(-1.5 * w, y, w, h);
        final isStart = row == 2;
        canvas.drawRect(
          rRect,
          Paint()..color = isStart ? col.withValues(alpha: 0.35) : Colors.white,
        );
        canvas.drawRect(rRect, strokeDark..strokeWidth = 1.4);
        if (isStart) {
          _drawText(canvas, '★', Offset(-w, cy), 20, col, FontWeight.w900);
        }

        final cRect = Rect.fromLTWH(-0.5 * w, y, w, h);
        canvas.drawRect(cRect, Paint()..color = row == 1 ? Colors.white : col);
        canvas.drawRect(cRect, strokeDark..strokeWidth = 1.4);

        final lRect = Rect.fromLTWH(0.5 * w, y, w, h);
        canvas.drawRect(lRect, Paint()..color = Colors.white);
        canvas.drawRect(lRect, strokeDark..strokeWidth = 1.4);
        if (row == 3) {
          _drawText(
            canvas,
            '★',
            Offset(w, cy),
            21,
            layout.armColors[(a + 7) % 8],
            FontWeight.w900,
          );
        }
      }
      canvas.restore();
    }
  }

  void _paintTokens(Canvas canvas, GameSnapshot g) {
    for (final tp in tokens) {
      final col = layout.colors[tp.seat];
      final isLegal = canAct &&
          g.phase == 'move' &&
          tp.seat == g.turn &&
          g.legal.contains(tp.token);
      final r = layout.tr * tp.scale;
      final center = Offset(tp.x, tp.y);

      if (isLegal) {
        final glowR = r + 5 + pulse * 5;
        canvas.drawCircle(
          center,
          glowR,
          Paint()
            ..color = Colors.white.withValues(alpha: 0.85 - pulse * 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5,
        );
      }

      // Shadow
      canvas.drawCircle(
        center + const Offset(0, 2.5),
        r,
        Paint()..color = Colors.black.withValues(alpha: 0.35),
      );

      // Outer rim
      canvas.drawCircle(center, r, Paint()..color = col);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = isLegal ? Colors.white : const Color(0xFF0F172A)
          ..style = PaintingStyle.stroke
          ..strokeWidth = isLegal ? 3.2 : 2.2,
      );

      // Inner pawn highlight
      canvas.drawCircle(
        center,
        r * 0.52,
        Paint()..color = Colors.white.withValues(alpha: 0.38),
      );
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset center,
    double fontSize,
    Color color,
    FontWeight weight,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      Offset(center.dx - painter.width / 2, center.dy - painter.height / 2),
    );
  }

  List<List<double>> _hexYardOffsets(int k) {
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

  @override
  bool shouldRepaint(covariant _LudoBoardPainter oldDelegate) => true;
}
