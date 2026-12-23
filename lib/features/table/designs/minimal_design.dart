import 'dart:math';

import 'package:material_ui/material_ui.dart' hide Card;

import '../../../app/format.dart';
import '../../../app/settings/table_design.dart';
import '../../../app/textes.dart';
import '../../../network/network.dart';
import 'design_model.dart';
import 'design_widgets.dart';

/// Couleurs du minimaliste.
final class MinimalTheme {
  /// Crée les couleurs.
  const MinimalTheme(this.background, this.ink, this.accent);

  /// Fond.
  final Color background;

  /// Texte.
  final Color ink;

  /// Accent.
  final Color accent;

  /// Papier, Nuit, Dos de carte, Bordeaux.
  static const all = [
    MinimalTheme(Color(0xFFFFFFFF), Color(0xFF111214), Color(0xFF1F3FFF)),
    MinimalTheme(Color(0xFF111214), Color(0xFFF1F1EE), Color(0xFF8FD3FF)),
    MinimalTheme(Color(0xFF1C3FAE), Color(0xFFFFFFFF), Color(0xFFFFDF5C)),
    MinimalTheme(Color(0xFF5B1226), Color(0xFFFFF4F1), Color(0xFFFFB3A1)),
  ];

  /// Couleurs choisies.
  static MinimalTheme of(DesignChoices choices) =>
      all[choices[DesignOption.minimalTheme]];

  /// Traits de séparation.
  Color get line => ink.withValues(alpha: 0.24);

  /// Texte secondaire.
  Color get dim => ink.withValues(alpha: 0.7);

  /// Texte sur l'accent.
  Color get onAccent => inkOn(accent);

  /// Bord des cartes : utile seulement sur un fond clair.
  Color? get cardEdge =>
      background.computeLuminance() > 0.6 ? const Color(0xFF111214) : null;
}

/// Design minimaliste : les informations nécessaires, rien d'autre.
class MinimalDesign extends StatelessWidget {
  /// Crée le design.
  const MinimalDesign({required this.model, super.key});

  /// Modèle.
  final DesignModel model;

  static const _radius = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = MinimalTheme.of(model.choices);
    return DesignLayout(
      style: TextStyle(
        fontFamily: 'InstrumentSans',
        color: theme.ink,
        height: 1.25,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      builder: (context, frame) {
        final em = frame.em;
        final up = model.raised;
        final gap = SizedBox(height: (up ? 0.55 : 1) * em);
        final hand = PeekHand(
          model: model,
          restWidth: frame.landscape
              ? min(4.3 * em, frame.size.height * 0.18)
              : min(5 * em, frame.size.width * 0.26),
          raisedWidth: frame.landscape
              ? min(6.4 * em, frame.size.height * 0.24)
              : min(8.6 * em, frame.size.width * 0.39),
          visible: 0.38,
          card: (card, width) => card == null
              ? FlatCard.back(
                  width: width,
                  radius: _radius,
                  back: _Back(theme: theme, em: em),
                  style: model.myStyle,
                )
              : FlatCard(
                  card: card,
                  width: width,
                  radius: _radius,
                  fourColors: model.fourColors,
                  edge: theme.cardEdge,
                ),
        );
        final bottom = [
          _MeRow(model: model, theme: theme, em: em),
          gap,
          if (!model.ui.spectator) ...[hand, gap],
          ColoredBox(
            color: theme.background,
            child: _Actions(
              model: model,
              theme: theme,
              em: em,
              height: (frame.landscape ? 3 : 3.4) * em,
            ),
          ),
        ];
        final info = _Info(model: model, theme: theme, em: em);
        final opponents = _Opponents(model: model, theme: theme, em: em);
        final middle = _Middle(
          model: model,
          theme: theme,
          em: em,
          landscape: frame.landscape,
        );
        if (frame.landscape) {
          return Padding(
            padding: EdgeInsets.fromLTRB(2 * em, 0.4 * em, 1.2 * em, em),
            child: Column(
              children: [
                info,
                Expanded(
                  child: Row(
                    children: [
                      Expanded(flex: 8, child: Center(child: opponents)),
                      SizedBox(width: 2.4 * em),
                      Expanded(
                        flex: 10,
                        child: Column(
                          children: [
                            Expanded(child: middle),
                            ...bottom,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }
        return Padding(
          padding: EdgeInsets.fromLTRB(1.2 * em, 0.6 * em, 1.2 * em, 1.4 * em),
          child: Column(
            children: [
              info,
              SizedBox(height: 0.5 * em),
              UpperArea(opponents: opponents, gap: gap, middle: middle),
              gap,
              ...bottom,
            ],
          ),
        );
      },
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.model, required this.theme, required this.em});

  final DesignModel model;
  final MinimalTheme theme;
  final double em;

  @override
  Widget build(BuildContext context) {
    final dim = TextStyle(color: theme.dim);
    final level = model.levelUp;
    return SizedBox(
      height: 2.4 * em,
      child: Row(
        children: [
          Text(model.streetText, style: dim),
          const Spacer(),
          if (level != null)
            Text(
              Textes.levelUp(level.index + 1, formatBlinds(level.blinds)),
              style: const TextStyle(fontWeight: FontWeight.w600),
            )
          else
            ClockBuilder(
              model: model,
              builder: (context, clock) =>
                  Text(model.blindsText(clock), style: dim),
            ),
          DesignMenu(model: model, color: theme.dim, size: 1.5 * em),
        ],
      ),
    );
  }
}

/// Une ligne par adversaire ; les lignes se resserrent si la place manque.
class _Opponents extends StatelessWidget {
  const _Opponents({
    required this.model,
    required this.theme,
    required this.em,
  });

  final DesignModel model;
  final MinimalTheme theme;
  final double em;

  @override
  Widget build(BuildContext context) {
    final seats = model.opponents;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wanted = (model.raised ? 2.1 : 2.9) * em;
        final available = constraints.maxHeight / max(1, seats.length);
        final height = min(wanted, available);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final s in seats)
              SizedBox(
                height: height,
                child: _Row(model: model, theme: theme, em: em, seat: s),
              ),
          ],
        );
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.model,
    required this.theme,
    required this.em,
    required this.seat,
  });

  final DesignModel model;
  final MinimalTheme theme;
  final double em;
  final SeatState seat;

  @override
  Widget build(BuildContext context) {
    final turn = model.isTurn(seat.seat);
    final out = DesignModel.isOut(seat);
    final cards = seat.cards;
    final ink = turn ? theme.onAccent : theme.ink;
    return Opacity(
      opacity: out ? 0.6 : 1,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 0.6 * em),
        decoration: BoxDecoration(
          color: turn ? theme.accent : null,
          borderRadius: turn ? BorderRadius.circular(8) : null,
          border: turn ? null : Border(bottom: BorderSide(color: theme.line)),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: ink),
          child: Stack(
            children: [
              Positioned.fill(
                child: Row(
                  children: [
                    Expanded(
                      child: _Name(
                        model: model,
                        seat: seat,
                        em: em,
                        color: ink,
                      ),
                    ),
                    SizedBox(width: 0.7 * em),
                    if (cards != null)
                      for (final c in cards)
                        Padding(
                          padding: EdgeInsets.only(left: 0.25 * em),
                          child: FlatCard(
                            card: c,
                            width: (model.raised ? 1.4 : 1.9) * em,
                            radius: 4,
                            fourColors: model.fourColors,
                            edge: theme.cardEdge,
                          ),
                        )
                    else
                      Text(
                        model.noteOf(seat),
                        style: TextStyle(color: turn || out ? ink : theme.dim),
                      ),
                    SizedBox(
                      width: 5.4 * em,
                      child: FitText(
                        model.chips(seat.stack),
                        alignment: Alignment.centerRight,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 2,
                child: TurnBar(
                  model: model,
                  seat: seat.seat,
                  color: theme.onAccent.withValues(alpha: 0.6),
                  height: 2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pseudo, bouton du donneur et œil.
class _Name extends StatelessWidget {
  const _Name({
    required this.model,
    required this.seat,
    required this.em,
    required this.color,
  });

  final DesignModel model;
  final SeatState seat;
  final double em;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Flexible(
        child: Text(
          seat.seat == model.ui.mySeat ? 'Vous' : seat.pseudo,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      if (model.table.buttonSeat == seat.seat)
        Semantics(
          label: 'Donneur',
          excludeSemantics: true,
          child: Container(
            width: 1.2 * em,
            height: 1.2 * em,
            margin: EdgeInsets.only(left: 0.45 * em),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 1.5),
            ),
            child: Text(
              Textes.dealer,
              style: TextStyle(fontSize: 0.72 * em, height: 1),
            ),
          ),
        ),
      if (model.isLooking(seat.seat))
        Padding(
          padding: EdgeInsets.only(left: 0.45 * em),
          child: EyeIcon(size: 1.35 * em, color: color),
        ),
    ],
  );
}

class _Middle extends StatelessWidget {
  const _Middle({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
  });

  final DesignModel model;
  final MinimalTheme theme;
  final double em;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final up = model.raised;
    final result = model.result;
    final width = (landscape ? (up ? 2.5 : 3.6) : (up ? 3.0 : 4.0)) * em;
    final board = model.table.board;
    final big = landscape ? 2.1 : (up ? 2.0 : 3.5);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (result != null) ...[
            Text(
              result.title,
              style: TextStyle(
                fontSize: (up || landscape ? 1.6 : 2.3) * em,
                fontWeight: FontWeight.w700,
                height: 1.1,
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 22 * em),
              child: Text(result.detail, textAlign: TextAlign.center),
            ),
          ] else ...[
            Text(Textes.pot, style: TextStyle(color: theme.dim)),
            Text(
              model.chips(model.table.potTotal),
              style: TextStyle(
                fontSize: big * em,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.03 * big * em,
                height: 1.05,
              ),
            ),
          ],
          SizedBox(height: (up ? 0.5 : 1) * em),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < 5; i++)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 0.22 * em),
                  child: i < board.length
                      ? FlatCard(
                          card: board[i],
                          width: width,
                          radius: MinimalDesign._radius,
                          fourColors: model.fourColors,
                          edge: theme.cardEdge,
                        )
                      : FlatCard.empty(
                          width: width,
                          radius: MinimalDesign._radius,
                          slot: theme.line,
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ma ligne : pseudo, indication, tapis ; ou le réglage de la mise.
class _MeRow extends StatelessWidget {
  const _MeRow({required this.model, required this.theme, required this.em});

  final DesignModel model;
  final MinimalTheme theme;
  final double em;

  @override
  Widget build(BuildContext context) {
    final me = model.me;
    final height = 2.9 * em;
    if (me == null) return SizedBox(height: em);
    if (model.sizing && model.request != null) {
      return SizedBox(
        height: height,
        child: Row(
          children: [
            for (final p in amountPresets(model))
              Padding(
                padding: EdgeInsets.only(right: 0.3 * em),
                child: _FlatButton(
                  label: p.label,
                  onTap: p.onTap,
                  width: 3 * em,
                  border: theme.line,
                  ink: theme.ink,
                  background: theme.background,
                ),
              ),
            Expanded(
              child: AmountSlider(model: model, color: theme.accent),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: height,
      child: Row(
        children: [
          Flexible(
            child: _Name(model: model, seat: me, em: em, color: theme.ink),
          ),
          SizedBox(width: 0.7 * em),
          Expanded(
            flex: 2,
            child: ClockBuilder(
              model: model,
              builder: (context, clock) => Text(
                myNote(model, clock),
                textAlign: TextAlign.right,
                maxLines: 2,
                style: TextStyle(color: theme.dim, height: 1.15),
              ),
            ),
          ),
          SizedBox(width: 0.7 * em),
          Text(
            model.chips(me.stack),
            style: TextStyle(fontSize: 1.7 * em, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Aide pour voir mes cartes.
const lookHint = 'Maintenir pour voir';

/// Indication de ma ligne : combinaison montrée, choix en attente, dernière
/// action ou aide pour voir mes cartes.
String myNote(DesignModel model, DesignClock clock) {
  final seat = model.ui.mySeat;
  switch (model.showChoice) {
    case ShowChoice.shown:
      return model.ui.shownHands[seat]?.label ?? Textes.cardsShown;
    case ShowChoice.asking:
      final s = clock.showSeconds;
      return s == null ? 'Montrer ?' : 'Montrer ? $s s';
    case ShowChoice.hidden:
      return Textes.cardsHidden;
    case ShowChoice.none:
  }
  if (seat != null && model.isTurn(seat) && clock.turnSeconds != null) {
    return clock.bank
        ? '${Textes.timeBank} ${clock.turnSeconds} s'
        : '${clock.turnSeconds} s';
  }
  final say = seat == null ? '' : model.sayOf(seat);
  if (say.isNotEmpty) return say;
  return model.seen || model.ui.myCards == null ? '' : lookHint;
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.model,
    required this.theme,
    required this.em,
    required this.height,
  });

  final DesignModel model;
  final MinimalTheme theme;
  final double em;
  final double height;

  @override
  Widget build(BuildContext context) {
    final buttons = model.buttons;
    return SizedBox(
      width: double.infinity,
      height: max(44, height),
      child: Stack(
        children: [
          Positioned.fill(
            child: buttons.isEmpty
                ? Center(
                    child: Text(model.waitingText, textAlign: TextAlign.center),
                  )
                : Row(
                    children: [
                      for (final (i, b) in buttons.indexed) ...[
                        if (i > 0) SizedBox(width: 0.5 * em),
                        Expanded(
                          flex: b.wide ? 16 : 10,
                          child: _FlatButton(
                            label: b.label,
                            onTap: b.onTap,
                            border: b.role == ButtonRole.primary
                                ? theme.accent
                                : theme.ink,
                            ink: b.role == ButtonRole.primary
                                ? theme.onAccent
                                : theme.ink,
                            background: b.role == ButtonRole.primary
                                ? theme.accent
                                : theme.background,
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          DesignAnnouncer(model: model),
        ],
      ),
    );
  }
}

class _FlatButton extends StatelessWidget {
  const _FlatButton({
    required this.label,
    required this.onTap,
    required this.border,
    required this.ink,
    required this.background,
    this.width,
  });

  final String label;
  final VoidCallback onTap;
  final Color border;
  final Color ink;
  final Color background;
  final double? width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: double.infinity,
    child: Material(
      color: background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(MinimalDesign._radius),
        side: BorderSide(color: border, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: FitText(
            label,
            style: DefaultTextStyle.of(context).style
                .copyWith(fontWeight: FontWeight.w600, color: ink),
          ),
        ),
      ),
    ),
  );
}

class _Back extends StatelessWidget {
  const _Back({required this.theme, required this.em});

  final MinimalTheme theme;
  final double em;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: theme.accent,
    child: Padding(
      padding: EdgeInsets.all(0.3 * em),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: theme.onAccent, width: 1.5),
        ),
      ),
    ),
  );
}
