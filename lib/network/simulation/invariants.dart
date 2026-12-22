import 'dart:convert';

import 'package:poker_engine/poker_engine.dart';

import '../protocol/game_payloads.dart';
import '../protocol/message_type.dart';
import '../protocol/table_event.dart';
import '../server/table_host.dart';
import '../util/json_fields.dart';

/// Statistiques et violations d'invariants relevées pendant une simulation.
final class SimulationLedger {
  /// Violations constatées (vide si tout va bien).
  final List<String> violations = [];

  /// Mains terminées.
  int hands = 0;

  /// Parties terminées.
  int games = 0;

  /// Mains terminées par un abattage.
  int showdowns = 0;

  /// Mains avec au moins un pot secondaire.
  int sidePotHands = 0;

  /// Pots partagés entre plusieurs gagnants.
  int splitPots = 0;

  /// Dépassements de temps.
  int timeouts = 0;

  /// Banques de temps enclenchées.
  int timeBanks = 0;

  /// Joueurs passés absents.
  int absents = 0;

  /// Pauses de l'hôte.
  int pauses = 0;

  /// Changements de niveau.
  int levelUps = 0;

  /// Erreurs reçues et attendues, par code.
  final Map<String, int> expectedErrors = {};

  /// Actions de chaos, par type.
  final Map<String, int> chaos = {};

  /// Instantanés appliqués sans animation (trou de version).
  int snaps = 0;

  /// Messages contrôlés par l'audit des fuites.
  int audited = 0;

  /// Enregistre une violation (les 50 premières seulement).
  void violation(String message) {
    if (violations.length < 50) violations.add(message);
  }

  /// Compte une action de chaos.
  void countChaos(String kind) => chaos[kind] = (chaos[kind] ?? 0) + 1;

  /// Compte une erreur attendue.
  void countExpected(String code) =>
      expectedErrors[code] = (expectedErrors[code] ?? 0) + 1;
}

/// Contrôles côté hôte, branchés sur les observateurs de [TableHost].
///
/// - Aucune carte d'un autre joueur ne part vers un joueur tant que le
///   joueur ne l'a pas montrée (abattage gagné, tapis avant la fin ou
///   choix).
/// - `SHOWDOWN` ne contient que des joueurs non couchés.
/// - Chaque instantané conserve le total des jetons.
/// - Chaque fin de partie a un seul vainqueur, qui a tous les jetons.
final class HostAuditor {
  /// Crée l'audit ; [host] est fourni dès qu'il existe.
  HostAuditor(this.ledger);

  /// Registre partagé.
  final SimulationLedger ledger;

  /// Table auditée.
  late final TableHost host;

  static final RegExp _cardPattern = RegExp(r'"([2-9TJQKA][shdc])"');

  /// Observateur des messages envoyés à un joueur.
  void onOutgoing(String playerId, MessageType type, String json) {
    ledger.audited++;
    final game = host.game;
    final hand = game?.hand;
    if (game == null || hand == null) return;
    final recipientSeat = game.seatOf(playerId);
    final revealed = host.publicSeats;
    final hidden = <String, int>{};
    for (final p in hand.players) {
      if (p.seat == recipientSeat || revealed.contains(p.seat)) continue;
      for (final c in p.holeCards) {
        hidden[c.code] = p.seat;
      }
    }
    if (hidden.isEmpty) return;
    for (final m in _cardPattern.allMatches(json)) {
      final owner = hidden[m.group(1)];
      if (owner != null) {
        ledger.violation(
          'Fuite : carte ${m.group(1)} du siège $owner envoyée à $playerId '
          'dans ${type.wire} (main ${hand.handNumber}).',
        );
      }
    }
  }

  /// Observateur des diffusions.
  void onBroadcast(MessageType type, String json) {
    final payload = asJsonMap(jsonDecode(json));
    switch (type) {
      case MessageType.tableState:
        final state = TableStatePayload.fromJson(payload);
        if (state.chipsAccounted != state.totalChips) {
          ledger.violation(
            'Jetons non conservés (v${state.stateVersion}) : '
            '${state.chipsAccounted} au lieu de ${state.totalChips}.',
          );
        }
        for (final e in state.events) {
          switch (e.type) {
            case TableEventType.timeout:
              ledger.timeouts++;
            case TableEventType.timeBank:
              ledger.timeBanks++;
            case TableEventType.absent:
              ledger.absents++;
            case TableEventType.pause:
              ledger.pauses++;
            case TableEventType.levelUp:
              ledger.levelUps++;
            default:
          }
        }
      case MessageType.showdown:
        final showdown = ShowdownPayload.fromJson(payload);
        final hand = host.game?.hand;
        for (final h in showdown.hands) {
          final p = hand?.player(h.seat);
          if (p == null || p.hasFolded) {
            ledger.violation(
              'SHOWDOWN montre le siège ${h.seat}, qui n\'est plus en lice.',
            );
          } else if (!_sameCards(p.holeCards, h.cards)) {
            ledger.violation('SHOWDOWN : cartes fausses pour ${h.seat}.');
          }
        }
      case MessageType.handResult:
        final result = HandResultPayload.fromJson(payload);
        ledger.hands++;
        if (result.wentToShowdown) ledger.showdowns++;
        if (result.pots.length > 1) ledger.sidePotHands++;
        ledger.splitPots += result.pots
            .where((p) => p.shares.length > 1)
            .length;
      case MessageType.gameOver:
        _checkGameOver(GameOverPayload.fromJson(payload));
      default:
    }
  }

  void _checkGameOver(GameOverPayload over) {
    ledger.games++;
    final total = host.game!.totalChips;
    final winners = over.standings.where((s) => s.place == 1).toList();
    if (winners.length != 1) {
      ledger.violation('Fin de partie avec ${winners.length} vainqueurs.');
      return;
    }
    if (winners.single.stack != total) {
      ledger.violation(
        'Le vainqueur a ${winners.single.stack} jetons au lieu de $total.',
      );
    }
    final places = over.standings.map((s) => s.place).toList();
    if (places.length != host.game!.players.length) {
      ledger.violation('Classement incomplet.');
    }
  }

  static bool _sameCards(List<Card> a, List<Card> b) =>
      a.length == b.length && a.toSet().containsAll(b);
}
