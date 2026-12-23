import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../../app/format.dart';
import '../../../app/settings/table_design.dart';
import '../../../app/textes.dart';
import '../../../network/network.dart';
import '../bet_sizing.dart';
import '../gesture_watch.dart';
import '../seat_layout.dart';
import '../table_screen.dart';
import '../table_ui.dart';
import 'help/combos.dart';
import 'seat_says.dart';

/// Minuteurs de la table, rafraîchis plusieurs fois par seconde.
final class DesignClock {
  /// Crée la photographie.
  const DesignClock({
    this.turnSeconds,
    this.turnFraction = 0,
    this.bank = false,
    this.showSeconds,
    this.levelMs,
  });

  /// Secondes restantes du joueur qui parle.
  final int? turnSeconds;

  /// Part du temps restante (1 : plein), par vingtièmes.
  final double turnFraction;

  /// Il utilise sa banque de temps.
  final bool bank;

  /// Secondes restantes pour montrer mes cartes.
  final int? showSeconds;

  /// Temps avant le prochain niveau de blinds, à la seconde.
  final int? levelMs;

  @override
  bool operator ==(Object other) =>
      other is DesignClock &&
      other.turnSeconds == turnSeconds &&
      other.turnFraction == turnFraction &&
      other.bank == bank &&
      other.showSeconds == showSeconds &&
      other.levelMs == levelMs;

  @override
  int get hashCode =>
      Object.hash(turnSeconds, turnFraction, bank, showSeconds, levelMs);
}

/// Rôle d'un bouton d'action, pour sa couleur.
enum ButtonRole {
  /// Se coucher, garder ses cartes cachées.
  negative,

  /// Action principale.
  primary,

  /// Miser ou relancer.
  raise,

  /// Retour.
  neutral,
}

/// Bouton d'action proposé au joueur.
final class DesignButton {
  /// Crée le bouton.
  const DesignButton(this.label, this.role, this.onTap, {this.wide = false});

  /// Texte.
  final String label;

  /// Rôle.
  final ButtonRole role;

  /// Action.
  final VoidCallback onTap;

  /// Plus large que les autres.
  final bool wide;
}

/// Choix de montrer ses cartes à la fin de la main.
enum ShowChoice {
  /// Rien à choisir.
  none,

  /// Le joueur peut encore choisir.
  asking,

  /// Il les garde cachées.
  hidden,

  /// Elles sont montrées.
  shown,
}

/// Commandes propres à un design (regarder ses cartes, régler sa mise…).
abstract interface class DesignActions {
  /// Lève ou repose mes cartes.
  void look({required bool looking});

  /// Ouvre ou ferme le réglage de la mise.
  void setSizing({required bool sizing});

  /// Change le montant choisi.
  void setAmount(num amount);

  /// Joue.
  void act(PlayerAction action);

  /// Montre mes cartes après la main.
  void showCards();

  /// Les garde cachées.
  void keepHidden();
}

/// Tout ce qu'un design affiche : l'état de la table et ce que fait le
/// joueur sur son écran.
final class DesignModel {
  /// Crée le modèle.
  const DesignModel({
    required this.ui,
    required this.choices,
    required this.says,
    required this.actions,
    required this.commands,
    required this.clock,
    this.looking = false,
    this.seen = false,
    this.sizing = false,
    this.amount = 0,
    this.showChoice = ShowChoice.none,
    this.levelUp,
    this.reducedMotion = false,
    this.gestures = const {},
  });

  /// État de la table.
  final TableUi ui;

  /// Mon apparence, si je l'ai choisie.
  PlayerStyle? get myStyle => ui.styleOf(ui.mySeat);

  /// Réglages des designs.
  final DesignChoices choices;

  /// Dernière action de chaque siège.
  final SeatSays says;

  /// Geste en cours de chaque siège.
  final Map<int, TableGesture> gestures;

  /// Commandes du design.
  final DesignActions actions;

  /// Commandes de la table.
  final TableCommands commands;

  /// Minuteurs.
  final ValueListenable<DesignClock> clock;

  /// Je regarde mes cartes.
  final bool looking;

  /// J'ai déjà regardé mes cartes pendant cette main.
  final bool seen;

  /// Je règle ma mise.
  final bool sizing;

  /// Montant choisi.
  final int amount;

  /// Choix de montrer mes cartes.
  final ShowChoice showChoice;

  /// Nouveau niveau de blinds à annoncer.
  final LevelInfo? levelUp;

  /// Animations réduites.
  final bool reducedMotion;

  /// Instantané.
  TableStatePayload get table => ui.table;

  /// Mon siège.
  SeatState? get me => ui.me;

  /// Main terminée.
  bool get ended => table.phase == WirePhase.complete;

  /// Mes cartes sont montrées à tous.
  bool get myCardsShown => me?.cards != null;

  /// Mes cartes sont levées : je les vois.
  bool get raised => ui.myCards != null && (looking || myCardsShown);

  /// Je suis couché ou éliminé.
  bool get out => isOut(me);

  /// Siège couché ou éliminé.
  static bool isOut(SeatState? s) =>
      s == null ||
      s.status == SeatStatus.folded ||
      s.status == SeatStatus.eliminated;

  /// Adversaires, dans l'ordre de parole après moi (tous les sièges pour un
  /// spectateur).
  List<SeatState> get opponents => [
    for (final seat in rotateSeats(table.seats.map((s) => s.seat), ui.mySeat))
      if (seat != ui.mySeat) ?ui.seat(seat),
  ];

  /// Demande d'action à laquelle je peux répondre.
  ActionRequestPayload? get request =>
      ui.connection == ConnectionStatus.connected && !table.paused
      ? ui.currentRequest
      : null;

  /// C'est au siège [seat] de parler.
  bool isTurn(int seat) =>
      table.phase == WirePhase.betting && table.turn?.seat == seat;

  /// Le siège [seat] regarde ses cartes.
  bool isLooking(int seat) =>
      seat == ui.mySeat ? looking && !myCardsShown : ui.looking.contains(seat);

  /// Vrai si les montants sont en grosses blinds.
  bool get inBigBlinds => choices[DesignOption.amounts] == 1;

  /// Vrai si les cartes ont quatre couleurs.
  bool get fourColors => choices[DesignOption.suits] == 1;

  /// Écrit un montant.
  String chips(int amount) => inBigBlinds
      ? formatBigBlinds(amount, ui.blinds.bigBlind)
      : formatChips(amount);

  /// Texte de la dernière action de [seat].
  String sayOf(int seat) => says[seat]?.text(chips) ?? '';

  /// Texte d'état d'un adversaire : absence, élimination, dernière action.
  String noteOf(SeatState s) {
    if (s.status == SeatStatus.eliminated) return Textes.eliminated;
    if (!s.connected) return Textes.offline;
    if (s.absent) return Textes.away;
    if (gestures[s.seat] case final g?) return gestureLabel(g);
    final won = ui.winnings[s.seat];
    if (ended && won != null) return '+ ${chips(won)}';
    if (ended && !isOut(s)) {
      return ui.currentResult?.wentToShowdown ?? false ? 'Cachées' : '';
    }
    return sayOf(s.seat);
  }

  /// Nom du tour d'enchères ou de l'étape.
  String get streetText {
    if (ended) {
      return ui.currentResult?.wentToShowdown ?? false
          ? 'Abattage'
          : Textes.handResult;
    }
    return switch (table.street) {
      Street.preflop => 'Préflop',
      Street.flop => 'Flop',
      Street.turn => 'Turn',
      Street.river => 'River',
      null => '',
    };
  }

  /// Blinds en cours, et temps avant le niveau suivant.
  String blindsText(DesignClock clock) {
    final blinds = inBigBlinds
        ? '0,5 / 1 BB'
        : '${formatChips(ui.blinds.smallBlind)} / '
              '${formatChips(ui.blinds.bigBlind)}';
    final ms = clock.levelMs;
    return ['Blindes $blinds', if (ms != null) formatClock(ms)].join(' · ');
  }

  /// Ligne d'information : le nouveau niveau de blinds, sinon les blinds.
  String headline(DesignClock clock) {
    final level = levelUp;
    return level == null
        ? blindsText(clock)
        : Textes.levelUp(level.index + 1, formatBlinds(level.blinds));
  }

  /// Nombre d'adversaires encore en jeu.
  int get rivals => opponents.where((s) => s.hasCards && !isOut(s)).length;

  /// Résultat de la main, ou `null` tant qu'elle n'est pas finie.
  ({String title, String detail})? get result {
    final r = ui.currentResult;
    final won = ui.winnings;
    if (!ended || r == null || won.isEmpty) return null;
    String name(int seat) =>
        seat == ui.mySeat ? 'Vous' : ui.seat(seat)?.pseudo ?? '?';
    if (won.length > 1) {
      return (
        title: r.pots.length > 1 ? 'Pots gagnés' : 'Pot partagé',
        detail: [
          for (final MapEntry(:key, :value) in won.entries)
            '${name(key)} ${chips(value)}',
        ].join(', '),
      );
    }
    final MapEntry(key: seat, value: amount) = won.entries.first;
    final label = _comboOf(seat);
    return (
      title: seat == ui.mySeat ? 'Pot gagné' : '${name(seat)} gagne',
      detail: label == null
          ? chips(amount)
          : '${chips(amount)} avec ${label.toLowerCase()}',
    );
  }

  /// Combinaison montrée par [seat], dans les mots des designs.
  String? _comboOf(int seat) {
    final cards = ui.seat(seat)?.cards;
    return cards != null && table.board.length == 5
        ? MyCombo.of(cards, table.board).name
        : ui.shownHands[seat]?.label;
  }

  /// Cartes du siège dont le combo est à mettre en avant : moi si je vois
  /// mes cartes, sinon le gagnant qui les a montrées à l'abattage.
  ({int seat, MyCombo combo})? get featured {
    final mine = ui.mySeat;
    final won = ended ? ui.winnings.keys.firstOrNull : null;
    if (mine != null && raised && (looking || won == null || won == mine)) {
      return (seat: mine, combo: MyCombo.of(ui.myCards!, table.board));
    }
    final cards = won == null ? null : ui.seat(won)?.cards;
    return cards != null && table.board.length == 5
        ? (seat: won!, combo: MyCombo.of(cards, table.board))
        : null;
  }

  /// Ce qu'il me reste à payer pour suivre.
  int get toCall {
    final s = me;
    if (s == null || out || ended) return 0;
    return min(max(0, table.currentBet - s.bet), s.stack);
  }

  /// Texte à la place des boutons quand il n'y a rien à faire.
  String get waitingText {
    final turn = table.turn;
    if (table.isOver) return Textes.gameOver;
    if (ui.connection != ConnectionStatus.connected) return Textes.reconnecting;
    if (ui.rebuyAsked) return Textes.rebuyAsked;
    if (ended) return Textes.nextHandSoon;
    if (turn != null && table.phase == WirePhase.betting) {
      if (turn.seat == ui.mySeat) return '';
      return Textes.waitingFor(ui.seat(turn.seat)?.pseudo ?? '…');
    }
    return ui.spectator ? Textes.spectator : '';
  }

  /// Boutons proposés (vide : rien à faire).
  List<DesignButton> get buttons {
    if (showChoice == ShowChoice.asking) {
      return [
        DesignButton(
          Textes.keepHidden,
          ButtonRole.negative,
          actions.keepHidden,
        ),
        DesignButton(Textes.showCards, ButtonRole.primary, actions.showCards),
      ];
    }
    final r = request;
    if (r == null) {
      return [
        if ((me?.absent ?? false) && !table.isOver && !ui.canAskRebuy)
          DesignButton(Textes.imBack, ButtonRole.primary, commands.sitBack),
        if (ui.canAskRebuy)
          DesignButton(Textes.askRebuy, ButtonRole.primary, commands.askRebuy),
      ];
    }
    final o = r.options;
    final sizer = BetSizing(o);
    if (sizing && sizer.canSize) {
      return [
        DesignButton(
          'Retour',
          ButtonRole.neutral,
          () => actions.setSizing(sizing: false),
        ),
        DesignButton(
          amount >= o.allInTo
              ? 'Tapis ${chips(amount)}'
              : o.canBet
              ? Textes.betTo(chips(amount))
              : Textes.raiseTo(chips(amount)),
          ButtonRole.primary,
          () => actions.act(sizer.actionFor(amount)),
          wide: true,
        ),
      ];
    }
    return [
      if (!o.canCheck)
        DesignButton(
          Textes.fold,
          ButtonRole.negative,
          () => actions.act(const PlayerAction.fold()),
        ),
      if (o.canCheck)
        DesignButton(
          'Check',
          ButtonRole.primary,
          () => actions.act(const PlayerAction.check()),
        )
      else if (o.callAmount > 0)
        DesignButton(
          o.callIsAllIn
              ? Textes.callAllIn(chips(o.callAmount))
              : Textes.call(chips(o.callAmount)),
          ButtonRole.primary,
          () => actions.act(const PlayerAction.call()),
        ),
      if (sizer.canSize)
        DesignButton(
          o.canBet ? Textes.bet : Textes.raise,
          ButtonRole.raise,
          () => actions.setSizing(sizing: true),
        )
      else if (o.canAllIn && !o.callIsAllIn)
        DesignButton(
          'Tapis ${chips(o.allInTo)}',
          ButtonRole.raise,
          () => actions.act(const PlayerAction.allIn()),
        ),
    ];
  }
}

/// Montant en grosses blinds, au dixième (« 12,5 BB »).
String formatBigBlinds(int amount, int bigBlind) {
  if (bigBlind <= 0) return formatChips(amount);
  final tenths = (amount * 10 / bigBlind).round();
  final whole = formatChips(tenths ~/ 10);
  return tenths % 10 == 0 ? '$whole BB' : '$whole,${tenths % 10} BB';
}
