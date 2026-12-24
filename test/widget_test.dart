import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:ludo/engine/ludo_game.dart';

void main() {
  test('LudoGame 2-8 player initialization and basic move', () {
    for (int n = 2; n <= 8; n++) {
      final g = LudoGame(n: n, rng: Random(42));
      expect(g.n, n);
      expect(g.k, 4);
      final roll = g.roll(6);
      expect(roll, 6);
      expect(g.legal, [0, 1, 2, 3]);
      final mv = g.move(0);
      expect(mv.to, 0);
      expect(g.tokens[0][0], 0);
    }
  });
}
