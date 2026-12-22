import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/features/table/designs/help/combos.dart';
import 'package:poker_local/features/table/designs/help/intuition.dart';
import 'package:poker_local/features/table/designs/help/odds.dart';

List<Card> c(String s) => Card.parseAll(s);

Odds odds(String hole, String board, int opponents) => computeOdds((
  hole: c(hole),
  board: c(board),
  opponents: opponents,
  samples: 6000,
  seed: 1,
));

void main() {
  group('combos', () {
    test('chaque exemple illustre sa combinaison', () {
      for (final (i, combo) in combos.indexed) {
        final mine = MyCombo.of(combo.cards.sublist(0, 2), [
          ...combo.cards.sublist(2),
        ]);
        expect(mine.level, i, reason: combo.name);
        if (i > 0) {
          expect(mine.used, combo.cards.take(combo.used).toSet());
        }
      }
    });

    test('mes cartes passent avant celles de la table', () {
      final m = MyCombo.of(c('Jh Th'), c('Qs Js Jd 3c 2c'));
      expect(m.name, 'Brelan de valets');
      expect(m.used, c('Jh Js Jd').toSet());
      expect(m.shared, isFalse);
      expect(MyCombo.of(c('Ah 9h'), c('Js Jd 4c')).shared, isTrue);
    });

    test('noms en français courant', () {
      expect(
        comboName(HandEvaluator.evaluate(c('5s 4s 3d 2c Ah'))),
        'Suite au cinq',
      );
      expect(
        comboName(HandEvaluator.evaluate(c('Qs Qd 7d 7c Ah'))),
        'Double paire, dames et sept',
      );
    });
  });

  group('chances', () {
    test('avant le flop, valeurs connues', () {
      final aces = odds('As Ah', '', 1);
      expect(aces.win, closeTo(0.85, 0.02));
      final low = odds('7s 2h', '', 1);
      expect(low.win + low.tie / 2, closeTo(0.346, 0.025));
      expect(odds('As Ah', '', 7).win, lessThan(0.45));
    });

    test('mêmes valeurs que la maquette au flop et à la river', () {
      // Main 1 de la maquette : V♥ 10♥ sur D♥ 9♣ 4♥.
      final flop = odds('Jh Th', 'Qh 9c 4h', 2);
      const wanted = [0.12488, 0.24977, 0.07216, 0.01203, 0.19149, 0.3469];
      for (final (i, p) in wanted.indexed) {
        expect(flop.finals[i], closeTo(p, 0.0001));
      }
      expect(flop.win, closeTo(0.61, 0.025));
      expect(flop.outs[HandCategory.flush], hasLength(9));
      expect(flop.outs[HandCategory.straight], hasLength(6));
      expect(flop.outs[HandCategory.pair], hasLength(14));
      final river = odds('Jh Th', 'Qh 9c 4h Jc 3h', 1);
      expect(river.finals[HandCategory.flush.index], 1);
      expect(river.outs, isEmpty);
    });

    test('écriture', () {
      expect(oddsPercent(0.004), '< 1 %');
      expect(oddsPercent(0.352), '35 %');
      expect(oddsFrequency(1 / 6), '1 sur 6');
      expect(oddsFrequency(0.61), '6 sur 10');
      expect(oddsFrequency(1 / 4100), '1 sur 4 000');
    });
  });

  group('intuition', () {
    Intuition read(
      String? hole,
      String board, {
      int toCall = 0,
      bool draws = false,
    }) => Intuition.read(
      hole: hole == null ? null : c(hole),
      board: c(board),
      toCall: toCall,
      pot: 100,
      bigBlind: 20,
      draws: draws,
    );

    test('cartes cachées : rien sur ma main', () {
      final i = read(null, 'Qh 9h 4h', toCall: 60);
      expect(i.hand, isNull);
      expect(i.table, 'Animée');
      expect(i.price, 'Cher');
      expect(i.mood, 2);
    });

    test('mots sur la main', () {
      expect(read('Ks Kd', '').hand, 'Très belle');
      expect(read('9s 2d', '').hand, 'Modeste');
      expect(read('Qs 2d', 'Qh 9c 4h').hand, 'Correcte');
      expect(read('9s 2d', 'Qh 9c 4h').hand, 'Fragile');
      expect(read('Ah 2d', 'Js Jd 4c').hand, 'Modeste');
    });

    test('tirages signalés seulement sur demande', () {
      expect(read('Jh Th', 'Qh 9c 4h').question, isNot(contains('Quatre')));
      expect(
        read('Jh Th', 'Qh 9c 4h', draws: true).question,
        startsWith('Quatre cœurs'),
      );
    });
  });
}
