import 'package:poker_engine/poker_engine.dart';

import '../../../network/network.dart';

/// Ce qu'un joueur a fait en dernier.
enum SayKind {
  /// Blind postée.
  blind('Blinde'),

  /// Couché.
  fold('Couché'),

  /// Parole.
  check('Check'),

  /// Suit une mise.
  call('Suit'),

  /// Mise.
  bet('Mise'),

  /// Relance.
  raise('Relance');

  const SayKind(this.label);

  /// Texte affiché.
  final String label;
}

/// Dernière action d'un joueur pendant le tour d'enchères.
final class Say {
  /// Crée l'action.
  const Say(this.kind, {this.amount = 0, this.allIn = false});

  /// Type.
  final SayKind kind;

  /// Total misé sur le tour.
  final int amount;

  /// Le joueur est à tapis.
  final bool allIn;

  /// Texte affiché, avec [chips] pour écrire les montants.
  String text(String Function(int amount) chips) => switch (kind) {
    SayKind.fold || SayKind.check => kind.label,
    _ => '${allIn ? 'Tapis' : kind.label} ${chips(amount)}',
  };

  @override
  bool operator ==(Object other) =>
      other is Say &&
      other.kind == kind &&
      other.amount == amount &&
      other.allIn == allIn;

  @override
  int get hashCode => Object.hash(kind, amount, allIn);

  @override
  String toString() => 'Say(${kind.name}, $amount${allIn ? ', tapis' : ''})';
}

/// Dernière action de chaque siège, suivie d'état en état (immuable).
final class SeatSays {
  /// Crée le suivi.
  const SeatSays([this._says = const {}]);

  /// Ce qu'on peut déduire d'un instantané seul (arrivée, reconnexion).
  factory SeatSays.fromSnapshot(TableStatePayload t) => SeatSays({
    for (final s in t.seats)
      s.seat: ?switch (s.status) {
        SeatStatus.folded => const Say(SayKind.fold),
        SeatStatus.allIn => Say(SayKind.call, amount: s.bet, allIn: true),
        _ when s.bet > 0 => Say(SayKind.bet, amount: s.bet),
        _ => null,
      },
  });

  final Map<int, Say> _says;

  /// Dernière action du siège [seat].
  Say? operator [](int seat) => _says[seat];

  /// Suivi après l'état [next], qui remplace [previous].
  SeatSays after(TableStatePayload previous, TableStatePayload next) {
    if (next.stateVersion != previous.stateVersion + 1) {
      return SeatSays.fromSnapshot(next);
    }
    final says = {..._says};
    for (final e in next.events) {
      final seat = e.seat;
      final kind = switch (e.type) {
        TableEventType.blinds => SayKind.blind,
        TableEventType.fold => SayKind.fold,
        TableEventType.check => SayKind.check,
        TableEventType.call => SayKind.call,
        TableEventType.bet => SayKind.bet,
        TableEventType.raise => SayKind.raise,
        _ => null,
      };
      if (e.type == TableEventType.handStart) {
        says.clear();
      } else if (e.type == TableEventType.board) {
        // Nouveau tour : seuls les couchés et les tapis restent affichés.
        says.removeWhere((_, s) => s.kind != SayKind.fold && !s.allIn);
      } else if (kind != null && seat != null) {
        final amount = e.data[kind == SayKind.blind ? 'amount' : 'to'];
        says[seat] = Say(
          kind,
          amount: amount is int ? amount : 0,
          allIn: e.data['allIn'] == true,
        );
      }
    }
    return SeatSays(Map.unmodifiable(says));
  }
}
