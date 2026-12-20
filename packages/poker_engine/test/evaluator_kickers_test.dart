import 'package:poker_engine/poker_engine.dart';
import 'package:test/test.dart';

import 'helpers.dart';

HandRank eval(String text) => HandEvaluator.evaluate(cards(text));

/// Compare deux joueurs sur le même tableau.
int duel(String board, String a, String b) =>
    eval('$a $board').compareTo(eval('$b $board'));

void main() {
  group('Kickers', () {
    test('paire : le premier kicker départage', () {
      expect(duel('Ah Ad 9c 6s 2h', 'Kc 3d', 'Qc 3h'), greaterThan(0));
    });

    test('paire : jusqu’au troisième kicker', () {
      expect(duel('Ah Ad Kc 6s 2h', '9c 3d', '8c 3h'), greaterThan(0));
    });

    test('paire : la cinquième carte ne compte pas (égalité)', () {
      // Meilleure main des deux : A A K Q J ; les petites cartes ne jouent pas.
      expect(duel('Ah Ad Kc Qs Jh', '3c 2d', '4c 2h'), 0);
    });

    test('double paire : kicker', () {
      expect(duel('Kh Kd 7c 7s 2h', 'Ac 3d', 'Qc 3h'), greaterThan(0));
    });

    test('double paire : la plus haute paire d’abord', () {
      expect(eval('Ah Ad 2c 2s 9h').beats(eval('Kh Kd Qc Qs 9d')), isTrue);
    });

    test('double paire : trois paires, le kicker peut être une paire', () {
      // Tableau K K 7 7 4 : avec 5 5, le joueur a K K 7 7 + kicker 5 (tiré
      // de sa paire) ; avec A x, kicker As : l'As gagne.
      expect(duel('Kh Kd 7c 7s 4h', '5c 5d', 'Ac 2d'), lessThan(0));
      // Et la paire de 5 bat bien un simple kicker 4 du tableau.
      expect(duel('Kh Kd 7c 7s 4h', '5c 5d', '3c 2d'), greaterThan(0));
    });

    test('brelan contre brelan', () {
      expect(duel('9h 9d 4c 6s 2h', '9c Kd', '9s Qh'), greaterThan(0));
      expect(eval('Kc Kd Kh 2s 3c').beats(eval('Qc Qd Qh As Kc')), isTrue);
    });

    test('carré : le kicker départage (carré sur le tableau)', () {
      expect(duel('8h 8d 8c 8s 2h', 'Ac 3d', 'Kc Qh'), greaterThan(0));
    });

    test('carré sur le tableau avec un As sur le tableau : égalité', () {
      expect(duel('8h 8d 8c 8s Ah', 'Kc 3d', 'Qc Jh'), 0);
    });

    test('full : brelan puis paire', () {
      expect(eval('Kc Kd Kh 2s 2c').beats(eval('Qc Qd Qh As Ac')), isTrue);
      expect(eval('Kc Kd Kh 3s 3c').beats(eval('Kc Kd Kh 2s 2c')), isTrue);
    });

    test('couleur : toutes les cartes comptent', () {
      expect(duel('Ah Th 7h 4h 2c', 'Kh 3d', 'Qh 3s'), greaterThan(0));
      expect(eval('Ah Kh 9h 5h 3h').beats(eval('Ad Kd 9d 5d 2d')), isTrue);
    });

    test('quinte contre quinte', () {
      expect(duel('9h 8d 7c 6s 2h', 'Tc 3d', '5c 3h'), greaterThan(0));
    });

    test('carte haute : cinq cartes comparées', () {
      expect(eval('Ac Qd 9h 7s 5d').beats(eval('Ac Qd 9h 7s 4d')), isTrue);
    });

    test('le tableau joue : partage', () {
      expect(duel('Ah Kd Qc Js Th', '2c 3d', '4c 5h'), 0);
      expect(duel('2h 2d 2c 3s 3h', 'Ac Kd', 'Qc Jh'), 0);
    });

    test('quinte flush contre quinte flush', () {
      expect(duel('9h 8h 7h 6h 2c', 'Th 3d', '5h 3s'), greaterThan(0));
    });
  });
}
