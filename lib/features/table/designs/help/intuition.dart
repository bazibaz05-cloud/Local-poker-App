import 'dart:math';

import 'package:poker_engine/poker_engine.dart';

import 'combos.dart';

/// Repères de Pif. Il ne lit que mes cartes (si je les regarde), la table et
/// le prix à payer : ni probabilité, ni action conseillée.
final class Intuition {
  const Intuition._({
    required this.hand,
    required this.table,
    required this.price,
    required this.question,
    required this.mood,
  });

  /// Lit la situation. [hole] est `null` quand mes cartes sont cachées ;
  /// [draws] : signaler quatre cartes sur cinq d'une couleur ou d'une suite.
  factory Intuition.read({
    required List<Card>? hole,
    required List<Card> board,
    required int toCall,
    required int pot,
    required int bigBlind,
    bool draws = false,
  }) {
    final (suit, suited) = _mostSuited(board);
    final run = _run(board);
    final paired = board.map((c) => c.rank).toSet().length < board.length;
    final risk =
        (suited > 2 ? suited - 1 : 0) +
        (run > 2 ? run - 2 : 0) +
        (paired ? 1 : 0);
    final (table, tableMood) = board.isEmpty
        ? ('Vide', 0)
        : risk < 1
        ? ('Calme', 0)
        : risk < 3
        ? ('Animée', 1)
        : ('Tendue', 2);
    final share = toCall / max(1, pot);
    final open = board.isEmpty;
    final (price, priceMood) = toCall <= 0
        ? ('Gratuit', 0)
        : (open ? toCall <= bigBlind : share < 0.2)
        ? ('Léger', 0)
        : (open ? toCall <= 4 * bigBlind : share < 0.4)
        ? ('Moyen', 1)
        : ('Cher', 2);

    final (hand, question) = hole != null
        ? _handWords(hole, board, tense: tableMood > 1, draws: draws)
        : (
            null,
            open
                ? toCall > 0
                      ? 'Quelqu’un a déjà payé pour jouer. '
                            'Vos cartes vous parlent-elles ?'
                      : 'La table est vide. Tout reste possible.'
                : priceMood == 2
                ? 'Grosse mise : une vraie force, '
                      'ou une envie de vous faire peur ?'
                : suited > 2
                ? '${_numbers[suited]} ${_suitNames[suit]} sur la table. '
                      'Qui pourrait avoir la couleur ?'
                : run > 2
                ? 'Des cartes se suivent sur la table. '
                      'Une suite se prépare-t-elle ?'
                : paired
                ? 'Une paire sur la table sert à tout le monde. '
                      'Qui en a une troisième ?'
                : toCall > 0
                ? 'La table est calme. Pourquoi cette mise ?'
                : 'La table est calme. '
                      'Que cachent ceux qui ne misent pas ?',
          );
    return Intuition._(
      hand: hand,
      table: table,
      price: price,
      question: question,
      mood: max(tableMood, priceMood),
    );
  }

  /// Mot sur ma main, ou `null` si mes cartes sont cachées.
  final String? hand;

  /// Mot sur la table.
  final String table;

  /// Mot sur le prix à payer.
  final String price;

  /// Question à se poser.
  final String question;

  /// Humeur de Pif : 0 tranquille, 1 aux aguets, 2 sur les nerfs.
  final int mood;

  static const _suitNames = {
    Suit.spades: 'piques',
    Suit.hearts: 'cœurs',
    Suit.diamonds: 'carreaux',
    Suit.clubs: 'trèfles',
  };
  static const _numbers = ['', '', 'Deux', 'Trois', 'Quatre', 'Cinq'];

  static (Suit, int) _mostSuited(List<Card> cards) {
    var best = (Suit.spades, 0);
    for (final s in Suit.values) {
      final n = cards.where((c) => c.suit == s).length;
      if (n > best.$2) best = (s, n);
    }
    return best;
  }

  /// Plus grand nombre de valeurs présentes dans une même suite de cinq.
  static int _run(List<Card> cards) {
    final values = {for (final c in cards) c.rank.value};
    if (values.contains(14)) values.add(1);
    var best = 0;
    for (var top = 5; top <= 14; top++) {
      best = max(
        best,
        [for (var i = 0; i < 5; i++) top - i].where(values.contains).length,
      );
    }
    return best;
  }

  static (String, String) _handWords(
    List<Card> hole,
    List<Card> board, {
    required bool tense,
    required bool draws,
  }) {
    final combo = MyCombo.of(hole, board);
    final level = combo.rank.category.index;
    final high = max(hole[0].rank.value, hole[1].rank.value);
    final low = min(hole[0].rank.value, hole[1].rank.value);
    final sameSuit = hole[0].suit == hole[1].suit;
    if (board.isEmpty) {
      final pair = high == low;
      final close = high - low < 3;
      return (
        pair
            ? (high > 9 ? 'Très belle' : 'Belle')
            : low > 9
            ? 'Belle'
            : high > 11 || close || sameSuit
            ? 'À voir'
            : 'Modeste',
        pair
            ? 'Vous avez déjà une paire. Tiendra-t-elle si de plus grosses '
                  'cartes arrivent ?'
            : sameSuit
            ? 'Deux ${_suitNames[hole[0].suit]} : il en faudrait encore '
                  'trois pour une couleur.'
            : close
            ? 'Vos cartes se suivent de près. La table vous aidera-t-elle ?'
            : 'Rien de lié pour le moment. Qu’espérez-vous voir sur la '
                  'table ?',
      );
    }
    final best = combo.rank.tiebreakers.first.value;
    final top = board.map((c) => c.rank.value).reduce(max);
    var (word, question) = switch (level) {
      0 => (
        'Modeste',
        'Pas encore de combo. Une paire chez un autre suffit à vous battre.',
      ),
      _ when combo.shared => (
        'Modeste',
        'Ce combo est posé sur la table : tout le monde le partage.',
      ),
      1 when best >= top => (
        'Correcte',
        'Aucune carte de la table ne dépasse votre paire. '
            'Qui peut avoir mieux ?',
      ),
      1 => (
        'Fragile',
        'Une carte de la table dépasse votre paire. Qui l’a touchée ?',
      ),
      _ => (
        level > 3 ? 'Très belle' : 'Belle',
        tense
            ? 'Joli combo, mais la table peut aussi servir les autres.'
            : 'Joli combo. Que raconte la façon de miser des autres ?',
      ),
    };
    if (draws && board.length < 5 && level < 5) {
      final all = [...hole, ...board];
      final (suit, count) = _mostSuited(all);
      if (count == 4 && hole.any((c) => c.suit == suit)) {
        question =
            'Quatre ${_suitNames[suit]} : encore un et c’est la couleur.';
      } else if (level < 4 && _run(all) == 4 && _run(board) < 4) {
        question =
            'Quatre cartes de suite possibles sur cinq : il en manque une.';
      }
    }
    return (word, question);
  }
}
