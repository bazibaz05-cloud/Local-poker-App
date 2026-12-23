import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/network/network.dart';

import 'host_harness.dart';

const _sec = Duration(seconds: 1);

/// Tête-à-tête lancé, sans banque de temps sauf mention contraire.
HostHarness _headsUp({
  Duration timeBank = Duration.zero,
  Duration? levelDuration,
  int startingStack = 2000,
}) {
  final h = HostHarness(
    config: TableConfig(
      timeBank: timeBank,
      levelDuration: levelDuration,
      startingStack: startingStack,
    ),
  );
  h
    ..join('Alice')
    ..join('Bob')
    ..start();
  return h;
}

ErrorCode? _lastErrorCode(FakeLink link) =>
    link.errors.isEmpty ? null : link.errors.last.code;

void main() {
  group('Salon', () {
    test('JOIN : accueil, jeton secret et salon diffusé à tous', () {
      final h = HostHarness();
      final alice = h.join('Alice');
      final bob = h.join('Bob');
      final ack = JoinAckPayload.fromJson(alice.last(MessageType.joinAck)!);
      expect(ack.playerId, 'p1');
      expect(ack.reconnected, isFalse);
      expect(decodeBase64Url(ack.playerToken), hasLength(16));
      expect(h.tokens['Bob'], isNot(ack.playerToken));
      final lobby = alice.lastLobby!;
      expect(lobby.players.map((p) => p.pseudo), ['Alice', 'Bob']);
      expect(lobby.canStart, isTrue);
      expect(lobby.phase, TablePhase.lobby);
      expect(bob.lastLobby!.players, hasLength(2));
    });

    test('pseudos refusés : vide, trop long, contrôle, déjà pris', () {
      final h = HostHarness();
      h.join('Alice');
      for (final (pseudo, code) in [
        ('   ', ErrorCode.pseudoInvalide),
        ('Treize_lettres', ErrorCode.pseudoInvalide),
        ('A\u0007b', ErrorCode.pseudoInvalide),
        ('aLiCe', ErrorCode.pseudoPris),
        (' Alice ', ErrorCode.pseudoPris),
      ]) {
        final link = h.join(pseudo);
        expect(link.errors.single.code, code, reason: pseudo);
        expect(link.errors.single.fatal, isTrue);
        expect(link.closeCode, CloseCodes.refused);
      }
      // 12 caractères, accents compris : accepté.
      expect(h.join('Éléonore_123').closed, isFalse);
    });

    test('table pleine', () {
      final h = HostHarness(config: TableConfig(maxPlayers: 2));
      h
        ..join('A')
        ..join('B');
      final c = h.join('C');
      expect(_lastErrorCode(c), ErrorCode.tablePleine);
      expect(c.closed, isTrue);
    });

    test('lancement : au moins 2 joueurs, puis plus aucune entrée', () {
      final h = HostHarness();
      h.join('Alice');
      expect(h.host.startGame, throwsA(isA<HostCommandException>()));
      h
        ..join('Bob')
        ..join('Chloé');
      h.host.startGame();
      expect(h.host.phase, TablePhase.playing);
      final start = StartGamePayload.fromJson(
        h.links['Alice']!.last(MessageType.startGame)!,
      );
      expect(start.seats.map((s) => s.pseudo).toSet(), {
        'Alice',
        'Bob',
        'Chloé',
      });
      expect(start.seats.map((s) => s.seat), [0, 1, 2]);
      expect(h.links['Bob']!.lastLobby!.phase, TablePhase.playing);
      final late = h.join('David');
      expect(_lastErrorCode(late), ErrorCode.partieDejaLancee);
      expect(h.host.startGame, throwsA(isA<HostCommandException>()));
    });

    test('exclusion dans le salon : retiré, jeton invalidé', () {
      final h = HostHarness();
      final alice = h.join('Alice');
      final bob = h.join('Bob');
      h.host.kick(h.ids['Bob']!);
      expect(bob.errors.single.code, ErrorCode.excluParHote);
      expect(bob.closeCode, CloseCodes.refused);
      expect(alice.lastLobby!.players.map((p) => p.pseudo), ['Alice']);
      final again = h.reconnect('Bob');
      expect(_lastErrorCode(again), ErrorCode.jetonJoueurInvalide);
      expect(() => h.host.kick('p99'), throwsA(isA<HostCommandException>()));
    });

    test("l'hôte-joueur est signalé et ne peut pas s'exclure", () {
      final h = HostHarness();
      final alice = h.join('Alice');
      h.host.markHostPlayer(h.ids['Alice']);
      final lobby = alice.lastLobby!;
      expect(lobby.hostPlays, isTrue);
      expect(lobby.players.single.isHost, isTrue);
      expect(
        () => h.host.kick(h.ids['Alice']!),
        throwsA(isA<HostCommandException>()),
      );
    });

    test('premier message inattendu ou mal formé : refus', () {
      final h = HostHarness();
      final a = h.open('a');
      h.sendOn(a, MessageType.ping, const {'t0': 1});
      expect(_lastErrorCode(a), ErrorCode.trameInvalide);
      expect(a.closeCode, CloseCodes.protocolError);
      final b = h.open('b');
      h.sendOn(b, MessageType.join, const {'pseudo': 42});
      expect(_lastErrorCode(b), ErrorCode.trameInvalide);
      expect(b.closed, isTrue);
    });

    test("PING : PONG immédiat avec l'heure de l'hôte", () {
      final h = HostHarness();
      h.join('Alice');
      h.advance(const Duration(milliseconds: 1234));
      h.send('Alice', MessageType.ping, const {'t0': 77});
      final pong = PongPayload.fromJson(
        h.links['Alice']!.last(MessageType.pong)!,
      );
      expect(pong.t0, 77);
      expect(pong.hostTime, 1234);
    });
  });

  group('Déroulé d\'une main', () {
    test('ordre : blinds, cartes privées, donne, puis demande au joueur', () {
      final h = HostHarness();
      final alice = h.join('Alice');
      h.join('Bob');
      h.host.startGame();
      alice.clear();
      h.advance(h.host.timings.gameStartDelay);
      final types = alice.types.where((t) => t != MessageType.actionRequest);
      expect(types.take(3), [
        MessageType.tableState,
        MessageType.dealPrivate,
        MessageType.tableState,
      ]);
      final first = TableStatePayload.fromJson(
        alice.of(MessageType.tableState)[0],
      );
      expect(first.events.map((e) => e.type), [
        TableEventType.handStart,
        TableEventType.blinds,
        TableEventType.blinds,
      ]);
      expect(first.seats.every((s) => !s.hasCards), isTrue);
      final second = TableStatePayload.fromJson(
        alice.of(MessageType.tableState)[1],
      );
      expect(second.events.first.type, TableEventType.deal);
      expect(second.stateVersion, first.stateVersion + 1);
      expect(second.turn, isNotNull);
      expect(second.turn!.deadline, 2000 + 30000);
      final toAct = h.links[h.toAct]!;
      expect(toAct.lastRequest!.deadline, 32000);
      expect(h.links[h.other]!.lastRequest, isNull);
    });

    test('chaque joueur ne reçoit que ses propres cartes', () {
      final h = HostHarness();
      for (final p in ['A', 'B', 'C', 'D']) {
        h.join(p);
      }
      h.start();
      final hand = h.host.game!.hand!;
      for (final pseudo in h.ids.keys) {
        final link = h.links[pseudo]!;
        final own = hand.player(h.seatOf(pseudo))!.holeCards;
        final deal = DealPrivatePayload.fromJson(
          link.last(MessageType.dealPrivate)!,
        );
        expect(deal.cards, own);
        final everything = link.sent.map((s) => s.raw).join();
        for (final p in hand.players) {
          if (p.seat == h.seatOf(pseudo)) continue;
          for (final c in p.holeCards) {
            expect(everything, isNot(contains('"${c.code}"')), reason: pseudo);
          }
        }
      }
    });

    test('tout le monde se couche : résultat, pot attribué, main suivante', () {
      final h = _headsUp();
      final alice = h.links['Alice']!;
      final first = h.toAct;
      h.act(first, const PlayerAction.fold());
      final result = HandResultPayload.fromJson(
        alice.last(MessageType.handResult)!,
      );
      expect(result.handNumber, 1);
      expect(result.wentToShowdown, isFalse);
      expect(
        result.pots.single.shares.single.seat,
        h.seatOf(_otherOf(h, first)),
      );
      expect(result.nextHandAt, h.clock.nowMs() + 6000);
      expect(alice.events.map((e) => e.type), contains(TableEventType.award));
      expect(alice.lastTable!.chipsAccounted, 4000);
      h.advance(const Duration(seconds: 6));
      expect(h.host.game!.handNumber, 2);
    });

    test('abattage : SHOWDOWN des mains en lice, au rythme de l\'hôte', () {
      final h = _headsUp();
      final alice = h.links['Alice']!;
      // Préflop : le bouton complète, la grosse blind parle.
      h.act(h.toAct, const PlayerAction.call());
      h.act(h.toAct, const PlayerAction.check());
      for (var street = 0; street < 3; street++) {
        // Les cartes suivantes arrivent après 800 ms.
        expect(h.host.game!.hand!.phase, HandPhase.waitingAdvance);
        h.advance(const Duration(milliseconds: 799));
        expect(h.host.game!.hand!.phase, HandPhase.waitingAdvance);
        h.advance(const Duration(milliseconds: 1));
        h.act(h.toAct, const PlayerAction.check());
        h.act(h.toAct, const PlayerAction.check());
      }
      expect(alice.last(MessageType.showdown), isNull);
      h.advance(const Duration(milliseconds: 800));
      final showdown = ShowdownPayload.fromJson(
        alice.last(MessageType.showdown)!,
      );
      expect(showdown.board, hasLength(5));
      expect(showdown.hands.every((s) => s.label.isNotEmpty), isTrue);
      final result = HandResultPayload.fromJson(
        alice.last(MessageType.handResult)!,
      );
      expect(result.wentToShowdown, isTrue);
      // Seuls les gagnants montrent leurs cartes.
      final winners = {for (final x in result.pots.single.shares) x.seat};
      expect({for (final x in showdown.hands) x.seat}, winners);
      expect({
        for (final x in alice.lastTable!.seats)
          if (x.cards != null) x.seat,
      }, winners);
      // Ordre : SHOWDOWN, HAND_RESULT puis TABLE_STATE.
      final i = alice.types.lastIndexOf(MessageType.showdown);
      expect(alice.types.sublist(i, i + 3), [
        MessageType.showdown,
        MessageType.handResult,
        MessageType.tableState,
      ]);
    });

    test('abattage : le perdant peut montrer ses cartes', () {
      final h = _headsUp();
      final alice = h.links['Alice']!;
      h.act(h.toAct, const PlayerAction.call());
      h.act(h.toAct, const PlayerAction.check());
      for (var street = 0; street < 3; street++) {
        h.untilBetting();
        h.act(h.toAct, const PlayerAction.check());
        h.act(h.toAct, const PlayerAction.check());
      }
      h.advance(const Duration(milliseconds: 800));
      final hidden = [
        for (final s in alice.lastTable!.seats)
          if (s.cards == null) s.seat,
      ];
      expect(hidden, hasLength(1));
      final loser = [
        'Alice',
        'Bob',
      ].firstWhere((p) => h.seatOf(p) == hidden.single);
      // Mauvaise main : ignorée sans erreur.
      h.send(
        loser,
        MessageType.showHand,
        const ShowHandPayload(handNumber: 9).toJson(),
      );
      expect(
        alice.lastTable!.seats.where((s) => s.cards == null),
        hasLength(1),
      );
      h.send(
        loser,
        MessageType.showHand,
        const ShowHandPayload(handNumber: 1).toJson(),
      );
      expect(alice.lastTable!.seats.every((s) => s.cards != null), isTrue);
      expect(alice.lastTable!.events.single.type, TableEventType.show);
      expect(
        ShowdownPayload.fromJson(alice.last(MessageType.showdown)!).hands,
        hasLength(2),
      );
      expect(alice.errors, isEmpty);
      // La main suivante ne garde rien.
      h.untilBetting();
      expect(alice.lastTable!.seats.every((s) => s.cards == null), isTrue);
    });

    test('main gagnée sans abattage : le gagnant montre, le couché non', () {
      final h = _headsUp();
      final alice = h.links['Alice']!;
      final folder = h.toAct;
      final winner = h.other;
      h.act(folder, const PlayerAction.fold());
      final show = const ShowHandPayload(handNumber: 1).toJson();
      h.send(folder, MessageType.showHand, show);
      expect(alice.lastTable!.seats.every((s) => s.cards == null), isTrue);
      h.send(winner, MessageType.showHand, show);
      final shown = alice.lastTable!.seats.where((s) => s.cards != null);
      expect(shown.single.seat, h.seatOf(winner));
    });

    test('montrer ses cartes pendant la main : ignoré', () {
      final h = _headsUp();
      h.send(
        'Bob',
        MessageType.showHand,
        const ShowHandPayload(handNumber: 1).toJson(),
      );
      expect(h.links['Alice']!.last(MessageType.showdown), isNull);
    });

    test('regards : diffusés, effacés quand le joueur se couche', () {
      final h = _headsUp();
      final alice = h.links['Alice']!;
      final actor = h.toAct;
      LookingPayload last() =>
          LookingPayload.fromJson(alice.last(MessageType.looking)!);
      final look = const LookPayload(looking: true).toJson();
      h.send(actor, MessageType.look, look);
      expect(last().seats, {h.seatOf(actor)});
      // Répété : rien de nouveau.
      h.send(actor, MessageType.look, look);
      expect(alice.of(MessageType.looking), hasLength(1));
      h.act(actor, const PlayerAction.fold());
      expect(last().seats, isEmpty);
      // Plus de cartes en main : le regard est ignoré.
      h.send(actor, MessageType.look, look);
      expect(h.host.lookingSeats, isEmpty);
    });

    test("regards : rien n'est envoyé à une appli qui les ignore", () {
      final h = HostHarness()..join('Alice');
      final old = h.open('Vieux');
      h.sendOn(old, MessageType.join, {'pseudo': 'Vieux'});
      h.start();
      h.send(
        'Alice',
        MessageType.look,
        const LookPayload(looking: true).toJson(),
      );
      expect(h.links['Alice']!.of(MessageType.looking), hasLength(1));
      expect(old.of(MessageType.looking), isEmpty);
    });

    test('apparence : vue par tous, gardée au retour, inconnu ignoré', () {
      final h = _headsUp();
      final bob = h.links['Bob']!;
      final style = const PlayerStyle()
          .withChoice(StylePart.hat, 5)
          .withChoice(StylePart.back, 6);
      PlayerStyle? seenByBob() =>
          LobbyStatePayload.fromJson(bob.last(MessageType.lobbyState)!).players
              .firstWhere((p) => p.pseudo == 'Alice')
              .style;
      expect(seenByBob(), isNull);
      final wire = SetStylePayload(style: style).toJson();
      h.send('Alice', MessageType.setStyle, wire);
      expect(seenByBob(), style);
      // Le même choix n'est pas rediffusé.
      final count = bob.of(MessageType.lobbyState).length;
      h.send('Alice', MessageType.setStyle, wire);
      expect(bob.of(MessageType.lobbyState), hasLength(count));
      h.reconnect('Alice');
      expect(seenByBob(), style);
      // Choix d'une version plus récente : ignorés, sans erreur.
      h.send('Alice', MessageType.setStyle, {
        'style': {
          'hat': 99,
          'moustache': 1,
          'skin': -2,
          'hair': 'x',
          'chip': 2,
        },
      });
      expect(seenByBob(), const PlayerStyle().withChoice(StylePart.chip, 2));
      h.send('Alice', MessageType.setStyle);
      expect(seenByBob(), isNull);
      expect(h.links['Alice']!.errors, isEmpty);
    });

    test('gestes : vus par toute la table, sans pouvoir la submerger', () {
      final h = _headsUp();
      final alice = h.links['Alice']!;
      final bob = h.links['Bob']!;
      JsonMap gesture(TableGesture g) => GesturePayload(gesture: g).toJson();
      h.send('Alice', MessageType.gesture, gesture(TableGesture.smoke));
      for (final link in [alice, bob]) {
        final seen = GesturedPayload.fromJson(link.last(MessageType.gestured)!);
        expect(seen.seat, h.seatOf('Alice'));
        expect(seen.gesture, TableGesture.smoke);
      }
      // Trop tôt : ignoré pour Alice, pas pour Bob.
      h
        ..send('Alice', MessageType.gesture, gesture(TableGesture.wave))
        ..send('Bob', MessageType.gesture, gesture(TableGesture.thumb));
      expect(bob.of(MessageType.gestured), hasLength(2));
      h
        ..advance(h.host.timings.gestureGap)
        ..send('Alice', MessageType.gesture, gesture(TableGesture.wave));
      expect(bob.of(MessageType.gestured), hasLength(3));
      expect(h.host.gestures[h.seatOf('Alice')]!.gesture, TableGesture.wave);
      // Geste d'une version plus récente : ignoré sans erreur.
      h
        ..advance(h.host.timings.gestureGap)
        ..send('Alice', MessageType.gesture, {'gesture': 'pirouette'});
      expect(bob.of(MessageType.gestured), hasLength(3));
      expect(alice.errors, isEmpty);
      expect(alice.closed, isFalse);
    });

    test('gestes : rien dans le salon, ni à une appli qui les ignore', () {
      final h = HostHarness()..join('Alice');
      final wave = const GesturePayload(gesture: TableGesture.wave).toJson();
      h.send('Alice', MessageType.gesture, wave);
      expect(h.links['Alice']!.of(MessageType.gestured), isEmpty);
      final old = h.open('Vieux');
      h.sendOn(old, MessageType.join, {'pseudo': 'Vieux'});
      h.start();
      h.send('Alice', MessageType.gesture, wave);
      expect(h.links['Alice']!.of(MessageType.gestured), hasLength(1));
      expect(old.of(MessageType.gestured), isEmpty);
    });

    test('tapis avant la fin : cartes montrées, 1,5 s entre les tours', () {
      final h = _headsUp();
      final alice = h.links['Alice']!;
      h.act(h.toAct, const PlayerAction.allIn());
      h.act(h.toAct, const PlayerAction.call());
      final reveal = alice.events.where((e) => e.type == TableEventType.reveal);
      expect(reveal, hasLength(1));
      expect(alice.lastTable!.seats.every((s) => s.cards != null), isTrue);
      h.advance(const Duration(milliseconds: 1499));
      expect(h.host.game!.hand!.board, isEmpty);
      h.advance(const Duration(milliseconds: 1));
      expect(h.host.game!.hand!.board, hasLength(3));
      h.advance(const Duration(milliseconds: 1500 * 3));
      expect(h.host.game!.hand!.phase, HandPhase.complete);
    });
  });

  group('Validation des actions', () {
    test('partie en pause : PARTIE_EN_PAUSE', () {
      final h = _headsUp();
      final actor = h.toAct;
      h.host.pause();
      h.act(actor, const PlayerAction.call());
      expect(_lastErrorCode(h.links[actor]!), ErrorCode.partieEnPause);
      expect(h.host.game!.hand!.toActSeat, h.seatOf(actor));
    });

    test('demande périmée ou mauvaise main : ACTION_PERIMEE', () {
      final h = _headsUp();
      final actor = h.toAct;
      final request = h.links[actor]!.lastRequest!;
      h.act(actor, const PlayerAction.call(), requestId: request.requestId - 1);
      expect(_lastErrorCode(h.links[actor]!), ErrorCode.actionPerimee);
      h.act(actor, const PlayerAction.call(), hand: 99);
      expect(_lastErrorCode(h.links[actor]!), ErrorCode.actionPerimee);
      expect(h.links[actor]!.errors.last.requestId, request.requestId);
    });

    test('pas son tour : PAS_VOTRE_TOUR (même avec le bon requestId)', () {
      final h = _headsUp();
      final actor = h.toAct;
      final waiting = h.other;
      final request = h.links[actor]!.lastRequest!;
      h.send(
        waiting,
        MessageType.playerAction,
        PlayerActionPayload.fromAction(
          requestId: request.requestId,
          handNumber: request.handNumber,
          action: const PlayerAction.fold(),
        ).toJson(),
      );
      expect(_lastErrorCode(h.links[waiting]!), ErrorCode.pasVotreTour);
      expect(h.host.game!.hand!.toActSeat, h.seatOf(actor));
    });

    test('action interdite : ERROR puis la même demande, même échéance', () {
      final h = _headsUp();
      final actor = h.toAct;
      final link = h.links[actor]!;
      final before = link.lastRequest!;
      link.clear();
      h.advance(const Duration(seconds: 3));
      h.act(actor, const PlayerAction.check(), requestId: before.requestId);
      expect(link.types, [MessageType.error, MessageType.actionRequest]);
      expect(link.errors.single.code, ErrorCode.actionInterdite);
      expect(link.errors.single.details, isNotEmpty);
      final again = link.lastRequest!;
      expect(again.requestId, before.requestId);
      expect(again.deadline, before.deadline);
      expect(again.remainingMs, before.remainingMs - 3000);
    });

    test('montants invalides : MONTANT_INVALIDE', () {
      final h = HostHarness(
        config: TableConfig(
          timeBank: Duration.zero,
          chipSet: ChipSet([
            const ChipDenomination(
              value: 5,
              color: 0xFFFFFFFF,
              nameFr: 'blanc',
            ),
            const ChipDenomination(
              value: 25,
              color: 0xFF00FF00,
              nameFr: 'vert',
            ),
          ]),
        ),
      );
      h
        ..join('Alice')
        ..join('Bob')
        ..start();
      final actor = h.toAct;
      final link = h.links[actor]!;
      for (final bad in const [
        PlayerAction.raise(30), // sous le minimum (40)
        PlayerAction.raise(42), // pas un multiple de 5
        PlayerAction.raise(5000), // plus que le tapis
        PlayerAction.of(ActionKind.raise), // montant manquant
      ]) {
        h.act(actor, bad);
        expect(_lastErrorCode(link), ErrorCode.montantInvalide, reason: '$bad');
      }
      final request = link.lastRequest!;
      h.send(actor, MessageType.playerAction, {
        'requestId': request.requestId,
        'handNumber': request.handNumber,
        'kind': 'raise',
        'amount': 60.5,
      });
      expect(_lastErrorCode(link), ErrorCode.montantInvalide);
      // Une relance correcte passe.
      h.act(actor, const PlayerAction.raise(60));
      expect(h.host.game!.hand!.currentBet, 60);
    });

    test('après le temps imparti : TEMPS_ECOULE', () {
      final h = _headsUp();
      final actor = h.toAct;
      final request = h.links[actor]!.lastRequest!;
      h.advance(const Duration(milliseconds: 30500));
      h.act(actor, const PlayerAction.call(), requestId: request.requestId);
      expect(_lastErrorCode(h.links[actor]!), ErrorCode.tempsEcoule);
    });

    test('dans la tolérance de 500 ms : acceptée', () {
      final h = _headsUp();
      final actor = h.toAct;
      final request = h.links[actor]!.lastRequest!;
      h.advance(const Duration(milliseconds: 30400));
      h.act(actor, const PlayerAction.call(), requestId: request.requestId);
      expect(h.links[actor]!.errors, isEmpty);
      expect(h.toAct, isNot(actor));
    });

    test('action dans le salon : ACTION_INTERDITE', () {
      final h = HostHarness();
      h.join('Alice');
      h.send('Alice', MessageType.playerAction, const {
        'requestId': 1,
        'handNumber': 1,
        'kind': 'fold',
      });
      expect(_lastErrorCode(h.links['Alice']!), ErrorCode.actionInterdite);
    });
  });

  group('Minuteurs', () {
    test('temps écoulé : couché face à une mise, parole sinon', () {
      final h = _headsUp();
      h.advance(const Duration(milliseconds: 30500));
      final events = h.links['Alice']!.events;
      expect(
        events.map((e) => e.type),
        containsAllInOrder([TableEventType.timeout, TableEventType.fold]),
      );
      expect(
        events.firstWhere((e) => e.type == TableEventType.fold).data['auto'],
        isTrue,
      );
      // Main suivante : le bouton complète, la grosse blind laisse filer.
      h.untilBetting();
      h.act(h.toAct, const PlayerAction.call());
      final bigBlind = h.toAct;
      h.advance(const Duration(milliseconds: 30500));
      final checks = h.links['Alice']!.events.where(
        (e) => e.type == TableEventType.check && e.seat == h.seatOf(bigBlind),
      );
      expect(checks.single.data['auto'], isTrue);
    });

    test('banque de temps : nouvelle échéance, temps consommé décompté', () {
      final h = _headsUp(timeBank: const Duration(seconds: 60));
      final actor = h.toAct;
      final link = h.links[actor]!;
      final first = link.lastRequest!;
      expect(first.usingTimeBank, isFalse);
      expect(first.timeBankMs, 60000);
      h.advance(const Duration(milliseconds: 30500));
      final bank = link.lastRequest!;
      expect(bank.requestId, first.requestId);
      expect(bank.usingTimeBank, isTrue);
      expect(bank.deadline, first.deadline + 60000);
      expect(
        h.links['Alice']!.events.map((e) => e.type),
        contains(TableEventType.timeBank),
      );
      h.advance(const Duration(seconds: 10));
      h.act(actor, const PlayerAction.call());
      expect(link.errors, isEmpty);
      // Utilisée de 32 s (échéance) à 42,5 s : 10,5 s.
      expect(h.host.timeBankOf(h.ids[actor]!), 60000 - 10500);
    });

    test('banque épuisée : temps écoulé et banque à zéro', () {
      final h = _headsUp(timeBank: const Duration(seconds: 20));
      final actor = h.toAct;
      h.advance(const Duration(milliseconds: 30500));
      h.advance(const Duration(milliseconds: 20000));
      expect(h.host.timeBankOf(h.ids[actor]!), 0);
      expect(
        h.links['Alice']!.events.map((e) => e.type),
        contains(TableEventType.timeout),
      );
    });

    test('joueur déconnecté : pas de banque de temps', () {
      final h = _headsUp(timeBank: const Duration(seconds: 60));
      final actor = h.toAct;
      h.host.detach(h.links[actor]!);
      h.advance(const Duration(milliseconds: 30500));
      expect(h.host.game!.hand!.phase, HandPhase.complete);
      expect(h.host.timeBankOf(h.ids[actor]!), 60000);
    });

    test('absent après 2 dépassements, actions rapides, retour', () {
      final h = HostHarness(config: TableConfig(timeBank: Duration.zero));
      for (final p in ['A', 'B', 'C']) {
        h.join(p);
      }
      h.start();
      final sleeper = h.toAct;
      final sleeperId = h.ids[sleeper]!;
      var timeouts = 0;
      // On fait jouer les autres jusqu'à 2 dépassements du dormeur.
      for (var guard = 0; guard < 200 && timeouts < 2; guard++) {
        h.untilBetting();
        if (h.toAct == sleeper) {
          h.advance(const Duration(milliseconds: 30500));
          timeouts++;
        } else {
          h.act(h.toAct, const PlayerAction.fold());
        }
      }
      expect(h.host.isAbsent(sleeperId), isTrue);
      expect(
        h.links['A']!.events.map((e) => e.type),
        contains(TableEventType.absent),
      );
      expect(h.links['A']!.lastTable!.seatOf(sleeperId)!.absent, isTrue);
      // Désormais, son action automatique part au bout d'une seconde.
      for (var guard = 0; guard < 50; guard++) {
        h.untilBetting();
        if (h.toAct == sleeper) break;
        h.act(h.toAct, const PlayerAction.fold());
      }
      expect(h.toAct, sleeper);
      final quick = h.links[sleeper]!.lastRequest!;
      expect(quick.deadline - h.clock.nowMs(), 1000);
      // « Je suis de retour » : minuteur complet.
      h.send(sleeper, MessageType.sitBack);
      expect(h.host.isAbsent(sleeperId), isFalse);
      final full = h.links[sleeper]!.lastRequest!;
      expect(full.requestId, greaterThan(quick.requestId));
      expect(full.deadline - h.clock.nowMs(), 30000);
      expect(
        h.links['A']!.events.map((e) => e.type),
        contains(TableEventType.back),
      );
    });

    test('niveaux : annoncé au minuteur, appliqué à la main suivante', () {
      final h = _headsUp(levelDuration: const Duration(minutes: 1));
      final alice = h.links['Alice']!;
      // Minuteur lancé avec la partie (t = 0).
      expect(alice.lastTable!.level.endsAt, 60000);
      // Il tombe pendant une main : rien ne change encore.
      h.advance(const Duration(seconds: 58));
      expect(h.host.game!.isHandInProgress, isTrue);
      expect(h.host.game!.pendingLevelIndex, 1);
      expect(h.host.game!.levelIndex, 0);
      expect(
        alice.events.map((e) => e.type),
        contains(TableEventType.levelNext),
      );
      for (var guard = 0; guard < 20 && h.host.game!.levelIndex == 0; guard++) {
        if (h.betting) h.act(h.toAct, const PlayerAction.fold());
        h.untilBetting();
      }
      expect(h.host.game!.levelIndex, 1);
      final up = alice.events.firstWhere(
        (e) => e.type == TableEventType.levelUp,
      );
      expect(up.data['sb'], 15);
      expect(up.data['bb'], 30);
    });

    test('pause : tout est figé, la reprise décale les échéances', () {
      final h = _headsUp(levelDuration: const Duration(minutes: 10));
      final actor = h.toAct;
      final link = h.links[actor]!;
      final request = link.lastRequest!;
      h.advance(const Duration(seconds: 10));
      expect(h.host.pause(), isTrue);
      expect(h.host.pause(), isFalse);
      final paused = h.links['Alice']!.lastTable!;
      expect(paused.paused, isTrue);
      expect(paused.turn!.remainingMs, 20000);
      expect(paused.level.endsAt, isNull);
      expect(paused.level.remainingMs, 600000 - 12000);
      h.advance(const Duration(minutes: 30));
      expect(h.host.game!.hand!.toActSeat, h.seatOf(actor));
      expect(h.host.game!.pendingLevelIndex, 0);
      expect(h.host.resume(), isTrue);
      final resumed = link.lastRequest!;
      expect(resumed.requestId, request.requestId);
      expect(resumed.deadline, request.deadline + 30 * 60000);
      expect(resumed.remainingMs, 20000);
      expect(
        h.links['Alice']!.lastTable!.level.endsAt,
        h.clock.nowMs() + 600000 - 12000,
      );
      h.act(actor, const PlayerAction.call());
      expect(link.errors, isEmpty);
    });

    test('pause entre deux mains : la main suivante attend la reprise', () {
      final h = _headsUp();
      h.act(h.toAct, const PlayerAction.fold());
      h.advance(const Duration(seconds: 2));
      h.host.pause();
      h.advance(const Duration(minutes: 5));
      expect(h.host.game!.handNumber, 1);
      h.host.resume();
      h.advance(const Duration(milliseconds: 3999));
      expect(h.host.game!.handNumber, 1);
      h.advance(const Duration(milliseconds: 1));
      expect(h.host.game!.handNumber, 2);
    });
  });

  group('Connexions', () {
    test('silence de 10 s : connexion fermée, joueur marqué déconnecté', () {
      final h = HostHarness(timings: const HostTimings());
      h
        ..join('Alice')
        ..join('Bob')
        ..start();
      final alice = h.links['Alice']!;
      final bob = h.links['Bob']!;
      for (var i = 0; i < 12; i++) {
        h.send('Bob', MessageType.ping, {'t0': i});
        h.advance(_sec);
      }
      expect(alice.closeCode, CloseCodes.silent);
      expect(bob.closed, isFalse);
      expect(h.host.isConnected(h.ids['Alice']!), isFalse);
      final state = bob.lastTable!;
      expect(state.seatOf(h.ids['Alice']!)!.connected, isFalse);
      expect(
        bob.events.map((e) => e.type),
        contains(TableEventType.disconnected),
      );
    });

    test(
      'reconnexion en pleine main : place, cartes et demande retrouvées',
      () {
        final h = _headsUp();
        final actor = h.toAct;
        final request = h.links[actor]!.lastRequest!;
        final cards = h.host.game!.hand!.player(h.seatOf(actor))!.holeCards;
        h.host.detach(h.links[actor]!);
        h.advance(const Duration(seconds: 5));
        final link = h.reconnect(actor, lastVersion: 3);
        expect(link.types.take(5), [
          MessageType.joinAck,
          MessageType.lobbyState,
          MessageType.startGame,
          MessageType.tableState,
          MessageType.dealPrivate,
        ]);
        expect(
          JoinAckPayload.fromJson(link.last(MessageType.joinAck)!).reconnected,
          isTrue,
        );
        expect(
          DealPrivatePayload.fromJson(link.last(MessageType.dealPrivate)!)
              .cards,
          cards,
        );
        final again = link.lastRequest!;
        expect(again.requestId, request.requestId);
        expect(again.deadline, request.deadline);
        expect(again.remainingMs, 25000);
        expect(
          h.links[h.other]!.events.map((e) => e.type),
          containsAllInOrder([
            TableEventType.disconnected,
            TableEventType.reconnected,
          ]),
        );
        h.act(actor, const PlayerAction.call());
        expect(link.errors, isEmpty);
      },
    );

    test('connexion zombie remplacée par la reconnexion', () {
      final h = _headsUp();
      final old = h.links['Alice']!;
      final fresh = h.reconnect('Alice');
      expect(old.closeCode, CloseCodes.replaced);
      expect(fresh.closed, isFalse);
      expect(h.host.isConnected(h.ids['Alice']!), isTrue);
      // L'ancienne connexion n'agit plus.
      h.host.detach(old);
      expect(h.host.isConnected(h.ids['Alice']!), isTrue);
    });

    test('jeton inconnu : JETON_JOUEUR_INVALIDE', () {
      final h = _headsUp();
      final link = h.reconnect('Alice', token: 'faux-jeton');
      expect(_lastErrorCode(link), ErrorCode.jetonJoueurInvalide);
      expect(link.closeCode, CloseCodes.refused);
    });

    test('départ en pleine partie : absent pour de bon, jeton invalidé', () {
      final h = HostHarness(config: TableConfig(timeBank: Duration.zero));
      for (final p in ['A', 'B', 'C']) {
        h.join(p);
      }
      h.start();
      final leaver = h.toAct;
      final id = h.ids[leaver]!;
      h.send(leaver, MessageType.leave);
      expect(h.links[leaver]!.closeCode, CloseCodes.normal);
      expect(h.host.isAbsent(id), isTrue);
      // Son action automatique part tout de suite.
      h.advance(Duration.zero);
      expect(h.toAct, isNot(leaver));
      expect(
        _lastErrorCode(h.reconnect(leaver)),
        ErrorCode.jetonJoueurInvalide,
      );
      final witness = h.links[_otherOf(h, leaver)]!;
      expect(witness.lastLobby!.players.map((p) => p.id), isNot(contains(id)));
      expect(
        witness.events.map((e) => e.type),
        containsAllInOrder([TableEventType.absent, TableEventType.timeout]),
      );
    });
  });

  group('Fin de partie', () {
    test('GAME_OVER avec un seul vainqueur, puis nouvelle partie', () {
      final h = _headsUp(startingStack: 200);
      final alice = h.links['Alice']!;
      for (
        var guard = 0;
        guard < 50 && h.host.phase == TablePhase.playing;
        guard++
      ) {
        h.untilBetting();
        if (!h.betting) break;
        final hand = h.host.game!.hand!;
        final legal = h.host.game!.legalActionsFor(hand.toActSeat!)!;
        h.act(
          h.toAct,
          legal.canAllIn
              ? const PlayerAction.allIn()
              : const PlayerAction.call(),
        );
      }
      expect(h.host.phase, TablePhase.over);
      final over = GameOverPayload.fromJson(alice.last(MessageType.gameOver)!);
      expect(over.standings.map((s) => s.place), [1, 2]);
      expect(over.standings.first.stack, 400);
      expect(alice.lastLobby!.phase, TablePhase.over);
      expect(alice.lastLobby!.canStart, isTrue);
      // Une réponse tardive après la fin est périmée, pas interdite.
      h.act('Alice', const PlayerAction.fold());
      expect(_lastErrorCode(alice), ErrorCode.actionPerimee);
      expect(alice.closed, isFalse);
      // Une reconnexion après la fin reçoit le classement.
      final back = h.reconnect('Bob');
      expect(back.last(MessageType.gameOver), isNotNull);
      h.host.startGame();
      expect(h.host.phase, TablePhase.playing);
      expect(
        StartGamePayload.fromJson(alice.last(MessageType.startGame)!)
            .gameNumber,
        2,
      );
    });
  });
}

String _otherOf(HostHarness h, String pseudo) =>
    h.ids.keys.firstWhere((p) => p != pseudo);
