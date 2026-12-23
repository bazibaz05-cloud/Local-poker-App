import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/app/format.dart';
import 'package:poker_local/app/session/session_controller.dart';
import 'package:poker_local/app/textes.dart';
import 'package:poker_local/app/theme.dart';
import 'package:poker_local/features/connection/connecting_view.dart';
import 'package:poker_local/features/connection/session_screen.dart';
import 'package:poker_local/features/lobby/blind_presets.dart';
import 'package:poker_local/features/lobby/manual_join_screen.dart';
import 'package:poker_local/features/table/bet_sizing.dart';
import 'package:poker_local/features/table/chips/chip_painter.dart';
import 'package:poker_local/features/table/hand_result.dart';
import 'package:poker_local/features/table/my_hand.dart';
import 'package:poker_local/features/table/seat_layout.dart';
import 'package:poker_local/features/table/seat_tile.dart';
import 'package:poker_local/features/table/table_screen.dart';
import 'package:poker_local/features/table/timer_ring.dart';
import 'package:poker_local/network/network.dart';

import 'ui_fixtures.dart';

ActionOptions options({
  bool canCheck = false,
  int callAmount = 20,
  bool canBet = false,
  bool canRaise = true,
  int minRaiseTo = 40,
  int maxRaiseTo = 2000,
  int currentBet = 20,
  int committed = 0,
  int stack = 2000,
  int potTotal = 30,
  int unit = 5,
}) => ActionOptions(
  canCheck: canCheck,
  callAmount: callAmount,
  callIsAllIn: false,
  canBet: canBet,
  canRaise: canRaise,
  minRaiseTo: minRaiseTo,
  maxRaiseTo: maxRaiseTo,
  canAllIn: true,
  allInTo: maxRaiseTo,
  currentBet: currentBet,
  committed: committed,
  stack: stack,
  potTotal: potTotal,
  chipUnit: unit,
);

void main() {
  group('Disposition des sièges', () {
    test('mon siège passe en premier, sens des aiguilles d’une montre', () {
      expect(rotateSeats([0, 1, 2, 3], 2), [2, 3, 0, 1]);
      expect(rotateSeats([5, 1, 3], 3), [3, 5, 1]);
      expect(rotateSeats([1, 2], null), [1, 2]);
      expect(rotateSeats([1, 2], 7), [1, 2]);
    });

    for (var n = 2; n <= 8; n++) {
      test('$n joueurs : places distinctes, dans le rectangle, moi en bas', () {
        final slots = layoutSeats(List.generate(n, (i) => i));
        expect(slots, hasLength(n));
        // Moi : en bas au centre.
        expect(slots.first.position.dx, closeTo(0.5, 1e-6));
        expect(slots.first.position.dy, greaterThan(0.85));
        for (final s in slots) {
          expect(s.position.dx, inInclusiveRange(0, 1));
          expect(s.position.dy, inInclusiveRange(0, 1));
          // La mise est plus près du centre que le siège.
          final toCenter = (s.position - const Offset(0.5, 0.5)).distance;
          final betToCenter = (s.bet - const Offset(0.5, 0.5)).distance;
          expect(betToCenter, lessThan(toCenter));
        }
        for (var i = 0; i < n; i++) {
          for (var j = i + 1; j < n; j++) {
            final d = (slots[i].position - slots[j].position).distance;
            expect(d, greaterThan(0.2), reason: 'sièges $i et $j trop proches');
          }
        }
        if (n > 2) {
          // Le joueur suivant est à ma gauche (côté gauche de l'écran).
          expect(slots[1].position.dx, lessThan(0.5));
          expect(slots.last.position.dx, greaterThan(0.5));
        } else {
          expect(slots[1].position.dy, lessThan(0.15));
        }
      });
    }
  });

  group('Montants de mise', () {
    test('arrondi à l’unité, bornes, tapis toujours atteignable', () {
      final s = BetSizing(options(maxRaiseTo: 1997));
      expect(s.clamp(10), 40);
      expect(s.clamp(52), 50);
      expect(s.clamp(53), 55);
      expect(s.clamp(1995), 1995);
      expect(s.clamp(1996), 1995);
      expect(s.clamp(1997), 1997);
      expect(s.clamp(5000), 1997);
    });

    test(
      'curseur logarithmique : même course pour doubler, chiffres ronds',
      () {
        final s = BetSizing(options(maxRaiseTo: 10240));
        expect(s.amountAt(0), 40);
        expect(s.amountAt(1), 10240);
        // 8 doublements entre 40 et 10 240 : à mi-course, 40 × 2⁴.
        expect(s.amountAt(0.5), closeTo(640, 10));
        expect(s.amountAt(0.25), 160);
        var last = 0;
        for (var i = 0; i <= 200; i++) {
          final t = i / 200;
          final amount = s.amountAt(t);
          expect(amount, greaterThanOrEqualTo(last));
          expect(amount % 5, 0);
          // Arrondi d'au plus 1/40 : le curseur reste sous le doigt.
          expect(s.positionOf(amount), closeTo(t, 0.012));
          last = amount;
        }
      },
    );

    test('curseur : tapis impair, plage vide ou très courte', () {
      final odd = BetSizing(options(maxRaiseTo: 1997));
      expect(odd.amountAt(1), 1997);
      expect(odd.positionOf(1997), 1);
      final none = BetSizing(options(minRaiseTo: 300, maxRaiseTo: 300));
      expect(none.amountAt(0.5), 300);
      expect(none.positionOf(300), 0);
      final short = BetSizing(options(minRaiseTo: 40, maxRaiseTo: 45));
      expect(short.amountAt(0.5), inInclusiveRange(40, 45));
    });

    test('raccourcis : B + f·(P + B − c)', () {
      // Préflop 10/20, je suis au bouton : B = 20, P = 30, c = 0.
      final s = BetSizing(options());
      expect(s.preset(BetPreset.pot), 70); // 20 + (30 + 20)
      expect(s.preset(BetPreset.half), 45); // 20 + 25
      expect(s.preset(BetPreset.threeQuarters), 60); // 20 + 37,5 → 57,5 → 60
      expect(s.preset(BetPreset.allIn), 2000);
      // Mise d'ouverture : B = 0, c = 0, P = 100.
      final open = BetSizing(
        options(
          canBet: true,
          canRaise: false,
          currentBet: 0,
          callAmount: 0,
          canCheck: true,
          minRaiseTo: 20,
          potTotal: 100,
        ),
      );
      expect(open.preset(BetPreset.half), 50);
      expect(open.preset(BetPreset.pot), 100);
      // Un raccourci sous le minimum est ramené au minimum.
      final small = BetSizing(options(minRaiseTo: 400));
      expect(small.preset(BetPreset.half), 400);
    });

    test('action envoyée : mise, relance ou tapis', () {
      final raise = BetSizing(options());
      expect(raise.actionFor(100).kind, ActionKind.raise);
      expect(raise.actionFor(100).amount, 100);
      expect(raise.actionFor(2000).kind, ActionKind.allIn);
      final bet = BetSizing(
        options(canBet: true, canRaise: false, currentBet: 0, minRaiseTo: 20),
      );
      expect(bet.actionFor(60).kind, ActionKind.bet);
      expect(bet.step(20), 20);
      expect(bet.step(0), 5);
    });
  });

  group('Jetons', () {
    test('piles par valeur, limitées en hauteur et en nombre', () {
      final stacks = chipStacksFor(1736, ChipSet.standard);
      expect(
        [for (final s in stacks) s.denomination.value],
        [1000, 500, 100, 25],
      );
      expect([for (final s in stacks) s.count], [1, 1, 2, 1]);
      final tall = chipStacksFor(7000, ChipSet.standard);
      expect(tall.single.count, 7);
      final capped = chipStacksFor(25000, ChipSet.standard);
      expect(capped.single.count, 10);
      expect(chipStacksFor(0, ChipSet.standard), isEmpty);
    });
  });

  group('Minuteur', () {
    test('vert, orange, rouge ; bleu en banque de temps', () {
      expect(timerColor(1, bank: false), AppColors.timerStart);
      expect(timerColor(0.5, bank: false), AppColors.timerMid);
      expect(timerColor(0.1, bank: false), AppColors.timerEnd);
      expect(timerColor(0.9, bank: true), AppColors.timerBank);
    });
  });

  group('Textes', () {
    test('montants, horloge, initiales', () {
      expect(formatChips(12500), '12\u202F500');
      expect(formatChips(999), '999');
      expect(formatClock(61000), '01:01');
      expect(formatClock(3601000), '1:00:01');
      expect(initialsOf('Jean-Do'), 'JD');
      expect(initialsOf('zoé'), 'ZO');
    });

    test('meilleure main', () {
      final hole = [Card.parse('As'), Card.parse('Ah')];
      expect(bestHandLabel(hole, const []), contains('As'));
      expect(bestHandLabel(null, const []), isNull);
    });

    test('prochain niveau', () {
      const level = LevelInfo(
        index: 0,
        blinds: BlindLevel(10, 20),
        next: BlindLevel(15, 30),
        pendingIndex: 0,
        endsAt: 1000,
        remainingMs: 90000,
      );
      expect(nextLevelText(level, 90000), 'prochain 15/30 dans 01:30');
      const pending = LevelInfo(
        index: 0,
        blinds: BlindLevel(10, 20),
        next: BlindLevel(15, 30),
        pendingIndex: 1,
        endsAt: null,
        remainingMs: null,
      );
      expect(nextLevelText(pending, null), 'prochain 15/30 à la main suivante');
      const last = LevelInfo(
        index: 3,
        blinds: BlindLevel(50, 100),
        next: null,
        pendingIndex: 3,
        endsAt: null,
        remainingMs: null,
      );
      expect(nextLevelText(last, null), isNull);
    });
  });

  group('Structures de blinds', () {
    test('le premier niveau garde les blinds saisies, puis croît', () {
      for (final preset in BlindPreset.values) {
        final levels = preset
            .build(smallBlind: 10, bigBlind: 20, unit: 5)
            .levels;
        expect(levels.first, const BlindLevel(10, 20));
        for (var i = 1; i < levels.length; i++) {
          expect(levels[i].bigBlind, greaterThan(levels[i - 1].bigBlind));
          expect(levels[i].bigBlind % 10, 0);
          expect(levels[i].smallBlind * 2, levels[i].bigBlind);
        }
      }
    });
  });

  group('Saisie manuelle', () {
    test('adresse, port et code vérifiés', () {
      expect(
        checkManualJoin(ip: '192.168.1', port: '8765', code: 'ABCDEFGH').error,
        Textes.invalidIp,
      );
      expect(
        checkManualJoin(ip: '192.168.1.4', port: '0', code: 'ABCDEFGH').error,
        Textes.invalidPort,
      );
      expect(
        checkManualJoin(ip: '192.168.1.4', port: '8765', code: 'ABC').error,
        Textes.invalidCode,
      );
      final ok = checkManualJoin(
        ip: ' 192.168.43.1 ',
        port: '8766',
        code: 'abcd-efgo',
      );
      expect(ok.error, isNull);
      expect(ok.target!.host, '192.168.43.1');
      expect(ok.target!.port, 8766);
      expect(ok.target!.verificationCode, 'ABCDEFG0');
    });
  });

  group('Étapes de connexion', () {
    test('Wi-Fi, table, sécurisation, salon', () {
      final info = JoinInfo(
        ssid: 'Table',
        password: 'secret12',
        security: WifiSecurity.wpa2,
        ip: '192.168.43.1',
        port: 8765,
        tableId: 'K7Q2MX',
        hostPublicKey: List.filled(32, 9),
      );
      final attempt = JoinAttempt(
        target: HostTarget.fromJoinInfo(info),
        pseudo: 'Alice',
        info: info,
        wifi: WifiStep.connecting,
      );
      var steps = connectionSteps(
        attempt: attempt,
        status: null,
        stage: null,
        inLobby: false,
      );
      expect(steps.map((s) => s.state), [
        StepStatus.active,
        StepStatus.pending,
        StepStatus.pending,
        StepStatus.pending,
      ]);
      steps = connectionSteps(
        attempt: attempt.copyWith(wifi: WifiStep.done),
        status: ConnectionStatus.connecting,
        stage: ConnectionStage.securing,
        inLobby: false,
      );
      expect(steps.map((s) => s.state), [
        StepStatus.done,
        StepStatus.done,
        StepStatus.active,
        StepStatus.pending,
      ]);
      steps = connectionSteps(
        attempt: null,
        status: ConnectionStatus.connected,
        stage: ConnectionStage.joined,
        inLobby: true,
      );
      expect(steps, hasLength(3));
      expect(steps.every((s) => s.state == StepStatus.done), isTrue);
      steps = connectionSteps(
        attempt: null,
        status: ConnectionStatus.failed,
        stage: ConnectionStage.idle,
        inLobby: false,
      );
      expect(steps.first.state, StepStatus.failed);
    });

    test('page de session', () {
      expect(sessionPage(SessionState.none, null, null), SessionPage.ended);
      final target = HostTarget(
        host: '1.2.3.4',
        port: 1,
        verificationCode: 'X',
      );
      final wifiFailed = SessionState(
        role: SessionRole.player,
        joining: JoinAttempt(
          target: target,
          pseudo: 'A',
          wifi: WifiStep.failed,
        ),
      );
      expect(sessionPage(wifiFailed, null, null), SessionPage.wifiFailed);
      final joining = SessionState(
        role: SessionRole.player,
        joining: JoinAttempt(target: target, pseudo: 'A'),
      );
      expect(sessionPage(joining, null, null), SessionPage.connecting);
    });
  });

  group('Sièges et résultats', () {
    test('texte d’état d’un siège', () {
      final h = playingTable(3);
      final ui = uiOf(h, 'Alice');
      final me = ui.me!;
      expect(seatStatusText(me), isNull);
      expect(seatStatusText(me, won: 150), '+150');
    });

    test('résultat d’une main sans abattage', () {
      final h = playingTable(2);
      final winner = h.other;
      h.act(h.toAct, const PlayerAction.fold());
      final ui = uiOf(h, 'Alice');
      final result = ui.currentResult!;
      final lines = handResultLines(ui, result);
      expect(lines.first, startsWith('$winner gagne'));
      expect(lines.last, Textes.noShowdown);
      expect(ui.winnings.keys, [h.seatOf(winner)]);
    });

    test('vue de table : ma demande, mes cartes', () {
      final h = playingTable(4);
      final ui = uiOf(h, h.toAct);
      expect(ui.currentRequest, isNotNull);
      expect(ui.myCards, hasLength(2));
      expect(ui.spectator, isFalse);
      final other = testNames.take(4).firstWhere((n) => n != h.toAct);
      expect(uiOf(h, other).currentRequest, isNull);
    });
  });
}
