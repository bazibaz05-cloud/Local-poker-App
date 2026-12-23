import 'package:flutter_test/flutter_test.dart';
import 'package:poker_engine/poker_engine.dart';
import 'package:poker_local/network/network.dart';

import '../app/ui_fixtures.dart';
import 'host_harness.dart';

/// Fait jouer deux joueurs à tapis, les autres se couchent, jusqu'à
/// l'élimination de l'un d'eux ; renvoie son pseudo.
String bustSomeone(HostHarness h) {
  for (var guard = 0; guard < 2000; guard++) {
    for (final p in h.host.game!.players) {
      if (p.isEliminated) {
        return h.ids.entries.firstWhere((e) => e.value == p.id).key;
      }
    }
    if (!h.betting) {
      h.clock.runNext();
      continue;
    }
    final who = h.toAct;
    final o = h.links[who]!.lastRequest!.options;
    final allIns = h.host.game!.hand!.players.where((p) => p.isAllIn).length;
    h.act(
      who,
      allIns >= 2
          ? const PlayerAction.fold()
          : o.canAllIn
          ? const PlayerAction.allIn()
          : const PlayerAction.call(),
    );
  }
  throw StateError('Personne n’est éliminé.');
}

void _conserved(HostHarness h) {
  final t = h.host.lastTableState!;
  expect(t.chipsAccounted, t.totalChips);
}

void main() {
  group('Exclusion en pleine partie', () {
    test('au tour du joueur : couché, éliminé, jetons partagés', () {
      final h = playingTable(4);
      final who = h.toAct;
      final watcher = h.links[h.ids.keys.firstWhere((p) => p != who)]!;
      h.host.kick(h.ids[who]!);
      expect(h.links[who]!.errors.last.code, ErrorCode.excluParHote);
      expect(h.links[who]!.closeCode, CloseCodes.refused);
      h.advance(Duration.zero);
      expect(watcher.events.last.type, isNot(TableEventType.eliminated));
      expect(h.host.game!.hand!.player(h.seatOf(who))!.hasFolded, isTrue);
      playOut(h);
      final seat = h.host.lastTableState!.seatOf(h.ids[who]!)!;
      expect(seat.status, SeatStatus.eliminated);
      expect(seat.stack, 0);
      final shared = watcher.events.firstWhere(
        (e) => e.type == TableEventType.chipsShared,
      );
      expect(shared.seat, h.seatOf(who));
      expect(shared.shares, hasLength(3));
      _conserved(h);
      expect(watcher.lastTable!.totalChips, 8000);
      expect(h.reconnect(who).errors.last.code, ErrorCode.jetonJoueurInvalide);
    });

    test('en pause : rien ne bouge avant la reprise', () {
      final h = playingTable(3);
      final who = h.toAct;
      h.host.pause();
      h.host.kick(h.ids[who]!);
      h.advance(const Duration(minutes: 5));
      expect(h.host.game!.hand!.player(h.seatOf(who))!.hasFolded, isFalse);
      h.host.resume();
      h.advance(const Duration(milliseconds: 1));
      expect(h.host.game!.hand!.player(h.seatOf(who))!.hasFolded, isTrue);
    });

    test('le dernier adversaire exclu entre deux mains : partie gagnée', () {
      final h = playingTable(2);
      playOut(h);
      h.host.kick(h.ids['Bob']!);
      expect(h.host.phase, TablePhase.over);
      final over = h.links['Alice']!.last(MessageType.gameOver)!;
      final winner = GameOverPayload.fromJson(over).standings.first;
      expect((winner.pseudo, winner.stack, winner.place), ('Alice', 4000, 1));
      _conserved(h);
      h.advance(const Duration(minutes: 1));
      expect(h.host.phase, TablePhase.over);
    });

    test('un joueur parti peut être exclu pour libérer sa place', () {
      final h = playingTable(3);
      h.send('Bob', MessageType.leave);
      expect(h.host.lastTableState!.seatOf(h.ids['Bob']!)!.absent, isTrue);
      h.host.kick(h.ids['Bob']!);
      playOut(h);
      expect(
        h.host.lastTableState!.seatOf(h.ids['Bob']!)!.status,
        SeatStatus.eliminated,
      );
      _conserved(h);
    });
  });

  group('Nouvelle chance', () {
    test('acceptée : tapis de départ, à table dès la main suivante', () {
      final h = playingTable(4);
      final out = bustSomeone(h);
      final link = h.links[out]!;
      h.send(out, MessageType.askRebuy);
      expect(h.host.rebuyAsks.single.pseudo, out);
      expect(link.lastTable!.rebuyAsks, {h.seatOf(out)});
      final before = h.host.lastTableState!.totalChips;
      expect(h.host.acceptRebuy(h.ids[out]!), isTrue);
      expect(h.host.rebuyAsks, isEmpty);
      final t = link.lastTable!;
      expect(t.rebuyAsks, isEmpty);
      expect(t.seatOf(h.ids[out]!)!.stack, h.host.config.startingStack);
      expect(t.totalChips, before + h.host.config.startingStack);
      _conserved(h);
      final hand = h.host.game!.handNumber;
      h.untilBetting();
      expect(h.host.game!.handNumber, hand + 1);
      expect(h.host.game!.hand!.player(h.seatOf(out)), isNotNull);
      _conserved(h);
    });

    test('refusée : annoncée, pas redemandée pendant la même main', () {
      final h = playingTable(4);
      final out = bustSomeone(h);
      h
        ..send(out, MessageType.askRebuy)
        ..host.refuseRebuy(h.ids[out]!);
      final link = h.links[out]!;
      expect(link.events.last.type, TableEventType.rebuyRefused);
      link.clear();
      h.send(out, MessageType.askRebuy);
      expect(h.host.rebuyAsks, isEmpty);
      expect(link.events.last.type, TableEventType.rebuyRefused);
      expect(h.host.acceptRebuy(h.ids[out]!), isFalse);
    });

    test('à deux, la partie finie reprend', () {
      final h = playingTable(
        2,
        config: TableConfig(levelDuration: const Duration(minutes: 10)),
      );
      final out = bustSomeone(h);
      expect(h.host.phase, TablePhase.over);
      h.send(out, MessageType.askRebuy);
      expect(h.host.acceptRebuy(h.ids[out]!), isTrue);
      expect(h.host.phase, TablePhase.playing);
      expect(h.links[out]!.lastLobby!.phase, TablePhase.playing);
      final model = modelOf(h, out);
      expect(model.table!.isOver, isFalse);
      expect(model.gameOver, isNull);
      expect(model.table!.level.endsAt, isNotNull);
      h.untilBetting();
      expect(h.host.game!.hand!.players, hasLength(2));
      _conserved(h);
    });

    test('à deux, plus personne en face : refusée', () {
      final h = playingTable(2);
      final out = bustSomeone(h);
      h
        ..send(out, MessageType.askRebuy)
        ..send(h.ids.keys.firstWhere((p) => p != out), MessageType.leave);
      expect(h.host.acceptRebuy(h.ids[out]!), isFalse);
      expect(h.host.phase, TablePhase.over);
    });

    test('l’hôte éliminé se l’accorde ; un joueur en jeu, un exclu, non', () {
      final h = playingTable(4);
      final out = bustSomeone(h);
      final other = h.ids.keys.firstWhere(
        (p) => !h.host.game!.playerById(h.ids[p]!)!.isEliminated,
      );
      h.send(other, MessageType.askRebuy);
      expect(h.host.rebuyAsks, isEmpty);
      h.host.markHostPlayer(h.ids[out]);
      h.send(out, MessageType.askRebuy);
      expect(h.host.game!.playerById(h.ids[out]!)!.isEliminated, isFalse);
    });
  });
}
