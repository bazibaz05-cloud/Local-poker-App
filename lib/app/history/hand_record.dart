import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';

/// Joueur d'une main de l'historique.
final class RecordedSeat {
  /// Crée le joueur.
  const RecordedSeat({
    required this.seat,
    required this.pseudo,
    this.cards,
    this.folded = false,
    this.won = 0,
  });

  /// Lit un joueur enregistré.
  factory RecordedSeat.fromJson(Object? item) {
    final json = jsonItem(item);
    return RecordedSeat(
      seat: json.reqInt('seat', min: 0, max: 7),
      pseudo: json.reqString('pseudo', maxLength: 64),
      cards: json['cards'] == null
          ? null
          : cardsFromWire(json, 'cards', maxLength: 2),
      folded: json['folded'] == true,
      won: json.optInt('won') ?? 0,
    );
  }

  /// Siège.
  final int seat;

  /// Pseudo.
  final String pseudo;

  /// Ses cartes : les miennes, ou celles qu'il a montrées à tous.
  final List<Card>? cards;

  /// Il s'est couché.
  final bool folded;

  /// Jetons gagnés dans les pots.
  final int won;

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    'seat': seat,
    'pseudo': pseudo,
    if (cards case final c?) 'cards': cardsToWire(c),
    if (folded) 'folded': true,
    if (won > 0) 'won': won,
  };
}

/// Action d'un joueur pendant une main.
final class RecordedAction {
  /// Crée l'action.
  const RecordedAction({
    required this.street,
    required this.seat,
    required this.type,
    this.amount = 0,
    this.allIn = false,
  });

  /// Lit une action enregistrée ; `null` si son type est inconnu.
  static RecordedAction? tryFromJson(Object? item) {
    final json = jsonItem(item);
    final type = TableEventType.tryFromWire(json.reqString('t', maxLength: 32));
    if (type == null) return null;
    return RecordedAction(
      street: json.reqInt('street', min: 0, max: Street.values.length - 1),
      seat: json.reqInt('seat', min: 0, max: 7),
      type: type,
      amount: json.optInt('amount') ?? 0,
      allIn: json['allIn'] == true,
    );
  }

  /// Rang du tour d'enchères ([Street.values]).
  final int street;

  /// Siège.
  final int seat;

  /// Blind, se coucher, parole, suivre, miser ou relancer.
  final TableEventType type;

  /// Jetons ajoutés (blind, suivre), ou mise totale du tour (miser,
  /// relancer).
  final int amount;

  /// Le joueur est à tapis.
  final bool allIn;

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    'street': street,
    'seat': seat,
    't': type.wire,
    if (amount > 0) 'amount': amount,
    if (allIn) 'allIn': true,
  };
}

/// Main terminée, telle que ce joueur l'a vue. Les cartes d'un autre joueur
/// n'y sont que s'il les a montrées.
final class HandRecord {
  /// Crée la main.
  const HandRecord({
    required this.tableId,
    required this.gameNumber,
    required this.handNumber,
    required this.endedAt,
    required this.seats,
    required this.board,
    required this.actions,
    this.mySeat,
    this.net,
    this.label,
    this.partial = false,
  });

  /// Lit une main enregistrée. Lève une [FormatException] si elle est
  /// illisible.
  factory HandRecord.fromJson(Object? item) {
    final json = jsonItem(item);
    return HandRecord(
      tableId: json.reqString('table', maxLength: 16),
      gameNumber: json.reqInt('game', min: 0),
      handNumber: json.reqInt('hand', min: 1),
      endedAt: DateTime.fromMillisecondsSinceEpoch(json.reqInt('at', min: 0)),
      seats: json.reqList('seats', RecordedSeat.fromJson, maxLength: 8),
      board: cardsFromWire(json, 'board', maxLength: 5),
      actions: [
        for (final a in json.reqList(
          'actions',
          RecordedAction.tryFromJson,
          maxLength: 1000,
        ))
          ?a,
      ],
      mySeat: json.optInt('me'),
      net: json.optInt('net'),
      label: json.optString('label', maxLength: 128),
      partial: json['partial'] == true,
    );
  }

  /// Table.
  final String tableId;

  /// Numéro de la partie à cette table.
  final int gameNumber;

  /// Numéro de la main dans la partie.
  final int handNumber;

  /// Heure de fin.
  final DateTime endedAt;

  /// Joueurs de la main, par siège.
  final List<RecordedSeat> seats;

  /// Cartes communes sorties.
  final List<Card> board;

  /// Actions, dans l'ordre.
  final List<RecordedAction> actions;

  /// Mon siège (absent si cet appareil ne jouait pas).
  final int? mySeat;

  /// Jetons que j'ai gagnés ou perdus, s'ils sont connus.
  final int? net;

  /// Main gagnante du pot principal, s'il y a eu abattage.
  final String? label;

  /// Une partie de la main n'a pas été vue (connexion perdue).
  final bool partial;

  /// Même main que [other].
  bool sameHand(HandRecord other) =>
      sameGame(other) && handNumber == other.handNumber;

  /// Main de la même partie que [other].
  bool sameGame(HandRecord other) =>
      tableId == other.tableId && gameNumber == other.gameNumber;

  /// Joueur du siège [seat].
  RecordedSeat? seatAt(int? seat) {
    for (final s in seats) {
      if (s.seat == seat) return s;
    }
    return null;
  }

  /// Moi, si je jouais.
  RecordedSeat? get me => seatAt(mySeat);

  /// Représentation JSON.
  Map<String, Object?> toJson() => {
    'table': tableId,
    'game': gameNumber,
    'hand': handNumber,
    'at': endedAt.millisecondsSinceEpoch,
    'seats': [for (final s in seats) s.toJson()],
    'board': cardsToWire(board),
    'actions': [for (final a in actions) a.toJson()],
    'me': ?mySeat,
    'net': ?net,
    'label': ?label,
    if (partial) 'partial': true,
  };
}
