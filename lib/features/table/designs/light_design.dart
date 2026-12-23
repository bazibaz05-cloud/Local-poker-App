import 'dart:math';

import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../app/settings/table_design.dart';
import '../../../app/textes.dart';
import '../../../network/network.dart';
import '../../style/style_view.dart';
import 'design_model.dart';
import 'design_widgets.dart';
import 'help/combos.dart';
import 'help/intuition.dart';
import 'help/pif.dart';
import 'minimal_design.dart' show lookHint, myNote;

/// Couleurs du débutant light.
final class LightTheme {
  /// Crée les couleurs.
  const LightTheme(this.table, this.panel, this.accent);

  /// Table.
  final Color table;

  /// Panneau du bas.
  final Color panel;

  /// Accent.
  final Color accent;

  /// Soleil, Menthe, Corail, Nuit.
  static const all = [
    LightTheme(Color(0xFFFFC727), Color(0xFFFFFDF5), Color(0xFF2F2BDB)),
    LightTheme(Color(0xFF8FE0C4), Color(0xFFFFFFFF), Color(0xFFC21F5B)),
    LightTheme(Color(0xFFFF7F66), Color(0xFFFFF8F3), Color(0xFF14508C)),
    LightTheme(Color(0xFF23324F), Color(0xFF10192B), Color(0xFFFFD45E)),
  ];

  /// Couleur sombre du texte et des cartes.
  static const dark = Color(0xFF1D1A10);

  /// Couleurs choisies.
  static LightTheme of(DesignChoices choices) =>
      all[choices[DesignOption.lightTheme]];

  /// Texte sur la table.
  Color get onTable => inkOn(table, dark: dark);

  /// Texte sur le panneau.
  Color get onPanel => inkOn(panel, dark: dark);

  /// Texte sur l'accent.
  Color get onAccent => inkOn(accent, dark: dark);
}

/// Design débutant light : combos allumés, échelle des combos et intuition
/// de Pif, sans aucun chiffre de probabilité.
class LightDesign extends StatefulWidget {
  /// Crée le design.
  const LightDesign({required this.model, super.key});

  /// Modèle.
  final DesignModel model;

  @override
  State<LightDesign> createState() => _LightDesignState();
}

class _LightDesignState extends State<LightDesign> {
  bool _help = false;

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final theme = LightTheme.of(model.choices);
    return DesignLayout(
      style: TextStyle(
        fontFamily: 'Fredoka',
        color: theme.onPanel,
        height: 1.25,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      builder: (context, frame) {
        final em = frame.em;
        final table = _Table(
          model: model,
          theme: theme,
          em: em,
          landscape: frame.landscape,
          onHelp: () => setState(() => _help = true),
        );
        final dock = _Dock(
          model: model,
          theme: theme,
          em: em,
          landscape: frame.landscape,
        );
        return ColoredBox(
          color: theme.table,
          child: Stack(
            children: [
              Positioned.fill(
                child: frame.landscape
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(flex: 108, child: table),
                          Expanded(flex: 100, child: dock),
                        ],
                      )
                    : Column(
                        children: [
                          Expanded(child: table),
                          dock,
                        ],
                      ),
              ),
              if (_help)
                Positioned.fill(
                  child: _Help(
                    model: model,
                    theme: theme,
                    em: em,
                    landscape: frame.landscape,
                    onClose: () => setState(() => _help = false),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Adversaires, pot et cartes communes.
class _Table extends StatelessWidget {
  const _Table({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
    required this.onHelp,
  });

  final DesignModel model;
  final LightTheme theme;
  final double em;
  final bool landscape;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final featured = model.featured;
    final used = featured?.combo.used ?? const <Card>{};
    final seats = model.opponents;
    final columns = seats.length <= 4
        ? max(1, seats.length)
        : (seats.length + 1) ~/ 2;
    final board = model.table.board;
    final result = model.result;
    final width = (landscape ? 3.6 : 4) * em;
    return DefaultTextStyle.merge(
      style: TextStyle(color: theme.onTable),
      child: CustomPaint(
        painter: _HillPainter(theme.table),
        child: Padding(
          padding: EdgeInsets.fromLTRB(em, 0.4 * em, em, 0.9 * em),
          child: Column(
            children: [
              SizedBox(
                height: 44,
                child: Row(
                  children: [
                    Expanded(
                      child: ClockBuilder(
                        model: model,
                        builder: (context, clock) => FitText(
                          model.levelUp == null
                              ? '${model.streetText}, '
                                    '${model.blindsText(clock).toLowerCase()}'
                              : model.headline(clock),
                          alignment: Alignment.centerLeft,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                    SizedBox(width: 0.5 * em),
                    FilledButton(
                      onPressed: onHelp,
                      style: FilledButton.styleFrom(
                        backgroundColor: theme.onTable,
                        foregroundColor: theme.table,
                        padding: EdgeInsets.symmetric(horizontal: em),
                        minimumSize: const Size(44, 38),
                        textStyle: DefaultTextStyle.of(context).style
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      child: const Text('Les combos'),
                    ),
                    SizedBox(
                      width: 2.4 * em,
                      child: DesignMenu(
                        model: model,
                        color: theme.onTable,
                        size: 1.6 * em,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 0.5 * em),
              for (var row = 0; row * columns < seats.length; row++)
                Padding(
                  padding: EdgeInsets.only(top: row == 0 ? 0 : 0.2 * em),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < columns; i++)
                        Expanded(
                          child: row * columns + i < seats.length
                              ? _Player(
                                  model: model,
                                  theme: theme,
                                  em: em,
                                  seat: seats[row * columns + i],
                                  index: row * columns + i,
                                  small: seats.length > 4 || landscape,
                                  used: used,
                                )
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      SizedBox(height: 0.4 * em),
                      if (result == null) ...[
                        const Text(Textes.pot),
                        Text(
                          model.chips(model.table.potTotal),
                          style: TextStyle(
                            fontSize: (landscape ? 1.8 : 2.3) * em,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                          ),
                        ),
                      ] else ...[
                        Text(
                          result.title,
                          style: TextStyle(
                            fontSize: (landscape ? 1.5 : 1.8) * em,
                            fontWeight: FontWeight.w600,
                            height: 1.1,
                          ),
                        ),
                        Text(result.detail),
                      ],
                      SizedBox(height: em),
                      Row(
                        children: [
                          for (var i = 0; i < 5; i++)
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 0.25 * em,
                              ),
                              child: i < board.length
                                  ? _Lit(
                                      model: model,
                                      theme: theme,
                                      card: board[i],
                                      width: width,
                                      used: used,
                                    )
                                  : FlatCard.empty(
                                      width: width,
                                      radius: 9,
                                      slot: theme.onTable.withValues(
                                        alpha: 0.32,
                                      ),
                                    ),
                            ),
                        ],
                      ),
                      SizedBox(height: 0.3 * em),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Carte allumée si elle forme le combo ; les autres s'assombrissent.
class _Lit extends StatelessWidget {
  const _Lit({
    required this.model,
    required this.theme,
    required this.card,
    required this.width,
    required this.used,
  });

  final DesignModel model;
  final LightTheme theme;
  final Card card;
  final double width;
  final Set<Card> used;

  @override
  Widget build(BuildContext context) {
    final lit = used.contains(card);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: lit ? 1 : 0),
      duration: model.reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 180),
      builder: (context, t, child) => Transform.translate(
        offset: Offset(0, -0.13 * width * t),
        child: child,
      ),
      child: FlatCard(
        card: card,
        width: width,
        radius: 9,
        fourColors: model.fourColors,
        highlight: lit ? theme.accent : null,
        dimmed: used.isNotEmpty && !lit,
        shadow: true,
      ),
    );
  }
}

/// Un adversaire : pastille à son initiale, tapis, dernière action.
class _Player extends StatelessWidget {
  const _Player({
    required this.model,
    required this.theme,
    required this.em,
    required this.seat,
    required this.index,
    required this.small,
    required this.used,
  });

  final DesignModel model;
  final LightTheme theme;
  final double em;
  final SeatState seat;
  final int index;
  final bool small;
  final Set<Card> used;

  static const _colors = [
    Color(0xFFC4335F),
    Color(0xFF1F7A6D),
    Color(0xFF7A4BC4),
    Color(0xFFB5501B),
    Color(0xFF2B5FA8),
    Color(0xFF6B6A1E),
    Color(0xFF8A3A7D),
  ];

  @override
  Widget build(BuildContext context) {
    final size = (small ? 2.7 : 3.3) * em;
    final turn = model.isTurn(seat.seat);
    final cards = seat.cards;
    final won = model.ended && model.ui.winnings.containsKey(seat.seat);
    final note = model.noteOf(seat);
    final wide = index.isEven;
    final shape = BorderRadius.only(
      topLeft: Radius.elliptical(size * (wide ? .38 : .58), size * .5),
      topRight: Radius.elliptical(size * (wide ? .62 : .42), size * .44),
      bottomRight: Radius.elliptical(size * (wide ? .55 : .4), size * .56),
      bottomLeft: Radius.elliptical(size * (wide ? .45 : .6), size * .48),
    );
    return Opacity(
      opacity: DesignModel.isOut(seat) ? 0.55 : 1,
      child: Column(
        children: [
          SizedBox(
            height: size + 0.3 * em,
            child: cards != null
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in cards)
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 0.12 * em),
                          child: _Lit(
                            model: model,
                            theme: theme,
                            card: c,
                            width: size * 0.68,
                            used: won ? used : const {},
                          ),
                        ),
                    ],
                  )
                : Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: size,
                        height: size,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _colors[index % _colors.length],
                          borderRadius: shape,
                          boxShadow: [
                            if (turn) ...[
                              BoxShadow(
                                color: theme.accent,
                                spreadRadius: 0.42 * em,
                              ),
                              BoxShadow(
                                color: theme.table,
                                spreadRadius: 0.2 * em,
                              ),
                            ],
                          ],
                        ),
                        child: switch (model.ui.styleOf(seat.seat)) {
                          final style? => FaceView(style, width: size * 0.76),
                          null => Text(
                            seat.pseudo.characters.firstOrNull?.toUpperCase() ??
                                '?',
                            style: TextStyle(
                              fontSize: size * 0.45,
                              height: 1,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        },
                      ),
                      if (model.table.buttonSeat == seat.seat)
                        Positioned(
                          right: -0.45 * em,
                          bottom: 0,
                          child: _Badge(
                            em: em,
                            child: Semantics(
                              label: 'Donneur',
                              excludeSemantics: true,
                              child: Text(
                                Textes.dealer,
                                style: TextStyle(
                                  fontSize: 0.82 * em,
                                  height: 1,
                                  color: LightTheme.dark,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (model.isLooking(seat.seat))
                        Positioned(
                          left: -0.7 * em,
                          top: -0.35 * em,
                          child: _Badge(
                            em: em * 1.25,
                            child: EyeIcon(
                              size: 1.25 * em,
                              color: LightTheme.dark,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          FitText(
            seat.pseudo,
            style: const TextStyle(fontWeight: FontWeight.w600, height: 1.2),
          ),
          if (seat.status != SeatStatus.eliminated)
            FitText(
              model.chips(seat.stack),
              style: TextStyle(fontSize: 0.86 * em, height: 1.2),
            ),
          SizedBox(
            height: 1.35 * em,
            child: note.isEmpty
                ? null
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: 0.55 * em),
                      decoration: ShapeDecoration(
                        color: theme.panel,
                        shape: const StadiumBorder(),
                      ),
                      child: Text(
                        note,
                        style: TextStyle(
                          color: theme.onPanel,
                          fontSize: 0.86 * em,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
          ),
          SizedBox(
            width: size,
            child: TurnBar(model: model, seat: seat.seat, color: theme.accent),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.em, required this.child});

  final double em;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: 1.3 * em,
    height: 1.3 * em,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Colors.white,
      boxShadow: [BoxShadow(color: Color(0x44000000), offset: Offset(0, 1.5))],
    ),
    child: child,
  );
}

/// Panneau du bas : mon combo, l'intuition, mes cartes et les boutons.
class _Dock extends StatelessWidget {
  const _Dock({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
  });

  final DesignModel model;
  final LightTheme theme;
  final double em;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final round = Radius.circular(1.8 * em);
    final gap = SizedBox(height: (landscape ? 0.35 : 0.7) * em);
    final playing = model.me != null && model.ui.myCards != null;
    final children = [
      if (model.me != null) ...[
        _Combo(model: model, theme: theme, em: em),
        gap,
      ],
      if (playing) ...[
        _PifBox(model: model, theme: theme, em: em, landscape: landscape),
        gap,
      ],
      if (model.me != null) ...[
        _Me(model: model, theme: theme, em: em, landscape: landscape),
        gap,
      ],
      _Actions(model: model, theme: theme, em: em, landscape: landscape),
    ];
    return Container(
      decoration: BoxDecoration(
        color: theme.panel,
        borderRadius: landscape
            ? BorderRadius.horizontal(left: round)
            : BorderRadius.vertical(top: round),
      ),
      padding: landscape
          ? EdgeInsets.fromLTRB(1.1 * em, 0.6 * em, 1.2 * em, 0.8 * em)
          : EdgeInsets.fromLTRB(em, 0.8 * em, em, 1.1 * em),
      child: landscape
          // Le panneau entier rétrécit si l'écran est trop bas.
          ? LayoutBuilder(
              builder: (context, constraints) => FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: constraints.maxWidth,
                  child: Column(children: children),
                ),
              ),
            )
          : Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}

/// Nom de mon combo et échelle à dix niveaux.
class _Combo extends StatelessWidget {
  const _Combo({required this.model, required this.theme, required this.em});

  final DesignModel model;
  final LightTheme theme;
  final double em;

  @override
  Widget build(BuildContext context) {
    final cards = model.ui.myCards;
    final combo = cards != null && model.raised
        ? MyCombo.of(cards, model.table.board)
        : null;
    final level = combo?.level ?? -1;
    return Column(
      children: [
        SizedBox(
          height: 1.75 * em,
          child: combo == null
              ? FitText(
                  model.me?.status == SeatStatus.eliminated
                      ? Textes.youAreOut
                      : cards == null
                      ? 'Vous jouerez à la prochaine main'
                      : 'Maintenez vos cartes pour voir votre combo',
                  alignment: Alignment.centerLeft,
                  style: TextStyle(fontSize: 0.9 * em),
                )
              : Row(
                  children: [
                    Expanded(
                      child: FitText(
                        combo.name,
                        alignment: Alignment.centerLeft,
                        style: TextStyle(
                          fontSize: 1.35 * em,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (combo.shared)
                      Text(
                        'Commun à tous',
                        style: TextStyle(fontSize: 0.86 * em),
                      ),
                  ],
                ),
        ),
        SizedBox(height: 0.3 * em),
        Semantics(
          label: combo == null
              ? 'Échelle des combos'
              : 'Niveau ${level + 1} sur ${combos.length}',
          child: SizedBox(
            height: 1.1 * em,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < combos.length; i++) ...[
                  if (i > 0) SizedBox(width: 0.22 * em),
                  Expanded(
                    child: Container(
                      height: (0.28 + 0.08 * i) * 1.1 * em,
                      decoration: BoxDecoration(
                        color: i <= level
                            ? theme.accent
                            : theme.onPanel.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(0.2 * em),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Pif, ses trois repères et sa question.
class _PifBox extends StatelessWidget {
  const _PifBox({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
  });

  final DesignModel model;
  final LightTheme theme;
  final double em;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final table = model.table;
    final idle = model.ended || model.out;
    final sense = Intuition.read(
      hole: model.raised ? model.ui.myCards : null,
      board: table.board,
      toCall: idle ? 0 : model.toCall,
      pot: table.potTotal,
      bigBlind: model.ui.blinds.bigBlind,
      draws: model.choices[DesignOption.draws] == 1,
    );
    final question = model.ended
        ? 'La main est finie. Aviez-vous senti venir ce résultat ?'
        : model.out
        ? 'Vous êtes couché. Observez : qui mise, et quand ?'
        : sense.question;
    Widget cue(String title, String word) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FitText(
            title,
            alignment: Alignment.centerLeft,
            style: TextStyle(fontSize: 0.84 * em),
          ),
          FitText(
            word,
            alignment: Alignment.centerLeft,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
    return Container(
      height: (landscape ? 6.6 : 7.6) * em,
      padding: EdgeInsets.fromLTRB(0.6 * em, 0.5 * em, 0.9 * em, 0.5 * em),
      decoration: BoxDecoration(
        color: Color.lerp(theme.panel, theme.table, 0.24),
        borderRadius: BorderRadius.circular(1.2 * em),
      ),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 4.6 * em,
            child: CustomPaint(
              painter: PifPainter(
                mood: model.ended ? 0 : sense.mood,
                color: theme.accent,
              ),
            ),
          ),
          SizedBox(width: 0.8 * em),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!idle) ...[
                  Row(
                    children: [
                      cue('Votre main', sense.hand ?? '?'),
                      SizedBox(width: 0.4 * em),
                      cue('La table', sense.table),
                      SizedBox(width: 0.4 * em),
                      cue('Le prix', sense.price),
                    ],
                  ),
                  SizedBox(height: 0.3 * em),
                ],
                Flexible(child: Text(question, overflow: TextOverflow.fade)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Mes cartes et mon tapis, ou le réglage de la mise.
class _Me extends StatelessWidget {
  const _Me({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
  });

  final DesignModel model;
  final LightTheme theme;
  final double em;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final me = model.me!;
    final cards = model.ui.myCards;
    final width = (landscape ? 3.6 : 4.5) * em;
    final featured = model.featured;
    final used = featured?.seat == me.seat
        ? featured!.combo.used
        : const <Card>{};
    final sizing = model.sizing && model.request != null;
    return Row(
      children: [
        if (cards != null)
          LookArea(
            model: model,
            child: Opacity(
              opacity: model.out && !model.raised ? 0.45 : 1,
              child: Row(
                children: [
                  for (final c in cards)
                    Padding(
                      padding: EdgeInsets.only(right: 0.45 * em),
                      child: model.raised
                          ? _Lit(
                              model: model,
                              theme: theme,
                              card: c,
                              width: width,
                              used: used,
                            )
                          : FlatCard.back(
                              width: width,
                              radius: 9,
                              back: _Back(theme.accent),
                              style: model.myStyle,
                            ),
                    ),
                ],
              ),
            ),
          ),
        SizedBox(width: 0.5 * em),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: sizing
                ? [
                    SizedBox(
                      height: 36,
                      child: AmountSlider(model: model, color: theme.accent),
                    ),
                    SizedBox(
                      height: max(40, 2.8 * em),
                      child: Row(
                        children: [
                          for (final (i, p) in amountPresets(
                            model,
                          ).indexed) ...[
                            if (i > 0) SizedBox(width: 0.3 * em),
                            Expanded(
                              child: _Button(
                                label: i == 0 ? '1/2 pot' : p.label,
                                onTap: p.onTap,
                                theme: theme,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ]
                : [
                    Row(
                      children: [
                        Expanded(
                          child: FitText(
                            model.table.buttonSeat == me.seat
                                ? 'Vous (donneur)'
                                : 'Vous',
                            alignment: Alignment.centerLeft,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        SizedBox(width: 0.4 * em),
                        Text(
                          model.chips(me.stack),
                          style: TextStyle(
                            fontSize: 1.3 * em,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      height: 1.4 * em,
                      width: double.infinity,
                      child: ClockBuilder(
                        model: model,
                        builder: (context, clock) {
                          final won = model.ended
                              ? model.ui.winnings[me.seat]
                              : null;
                          final note = myNote(model, clock);
                          return FitText(
                            won != null
                                ? 'Gagné : ${model.chips(won)}'
                                : note == lookHint
                                ? ''
                                : note,
                            alignment: Alignment.centerLeft,
                          );
                        },
                      ),
                    ),
                    if (cards != null) ...[
                      SizedBox(height: 0.2 * em),
                      LookArea(
                        model: model,
                        child: Container(
                          width: double.infinity,
                          height: max(40, 2.7 * em),
                          padding: EdgeInsets.symmetric(horizontal: 0.4 * em),
                          decoration: BoxDecoration(
                            color: model.looking ? theme.accent : null,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: theme.accent, width: 2),
                          ),
                          child: FitText(
                            model.myCardsShown ? Textes.cardsShown : lookHint,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: model.looking
                                  ? theme.onAccent
                                  : theme.onPanel,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
          ),
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
  });

  final DesignModel model;
  final LightTheme theme;
  final double em;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final buttons = model.buttons;
    return SizedBox(
      width: double.infinity,
      height: max(44, (landscape ? 2.8 : 3.3) * em),
      child: Stack(
        children: [
          Positioned.fill(
            child: buttons.isEmpty
                ? Center(child: FitText(model.waitingText))
                : Row(
                    children: [
                      for (final (i, b) in buttons.indexed) ...[
                        if (i > 0) SizedBox(width: 0.5 * em),
                        Expanded(
                          flex: b.wide ? 16 : 10,
                          child: _Button(
                            label: b.label,
                            onTap: b.onTap,
                            theme: theme,
                            filled: b.role == ButtonRole.primary,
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

class _Button extends StatelessWidget {
  const _Button({
    required this.label,
    required this.onTap,
    required this.theme,
    this.filled = false,
  });

  final String label;
  final VoidCallback onTap;
  final LightTheme theme;
  final bool filled;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: Material(
      color: filled ? theme.accent : theme.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: filled ? theme.accent : theme.onPanel,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: FitText(
            label,
            style: DefaultTextStyle.of(context).style.copyWith(
              fontWeight: FontWeight.w600,
              color: filled ? theme.onAccent : theme.onPanel,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Aide : les dix combos, du plus fort au plus faible.
class _Help extends StatelessWidget {
  const _Help({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
    required this.onClose,
  });

  final DesignModel model;
  final LightTheme theme;
  final double em;
  final bool landscape;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final c in combos.reversed)
        Container(
          constraints: BoxConstraints(minHeight: 3.6 * em),
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: theme.onPanel.withValues(alpha: 0.18)),
            ),
          ),
          padding: EdgeInsets.symmetric(vertical: 0.35 * em),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      style: TextStyle(
                        fontSize: 1.08 * em,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(c.short, style: TextStyle(fontSize: 0.86 * em)),
                  ],
                ),
              ),
              SizedBox(width: 0.7 * em),
              for (final (i, card) in c.cards.indexed)
                Padding(
                  padding: EdgeInsets.only(left: 0.32 * em),
                  child: Opacity(
                    opacity: i < c.used ? 1 : 0.5,
                    child: FlatCard(
                      card: card,
                      width: 1.95 * em,
                      radius: 5,
                      fourColors: model.fourColors,
                      edge: const Color(0x55000000),
                      highlight: i < c.used ? theme.accent : null,
                    ),
                  ),
                ),
              SizedBox(width: 0.2 * em),
            ],
          ),
        ),
    ];
    final half = items.length ~/ 2;
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Aide des combos',
      child: ColoredBox(
        color: theme.panel,
        child: Padding(
          padding: EdgeInsets.fromLTRB(em, 0.6 * em, em, 0.8 * em),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'La valeur des combos',
                      style: TextStyle(
                        fontSize: 1.45 * em,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FilledButton(
                    onPressed: onClose,
                    style: FilledButton.styleFrom(
                      backgroundColor: theme.accent,
                      foregroundColor: theme.onAccent,
                      textStyle: DefaultTextStyle.of(context).style
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    child: const Text('Fermer'),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: landscape
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(children: items.sublist(0, half)),
                            ),
                            SizedBox(width: 1.6 * em),
                            Expanded(
                              child: Column(children: items.sublist(half)),
                            ),
                          ],
                        )
                      : Column(children: items),
                ),
              ),
              Text(
                'Le plus fort en haut. À combo égal, les cartes les plus '
                'hautes l’emportent.',
                style: TextStyle(fontSize: 0.9 * em),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dos uni à la pastille blanche.
class _Back extends StatelessWidget {
  const _Back(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _BackPainter(color), child: const SizedBox.expand());
}

class _BackPainter extends CustomPainter {
  const _BackPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final white = Paint()..color = Colors.white;
    canvas
      ..drawRect(rect, white)
      ..drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(size.width * 0.065),
          const Radius.circular(6),
        ),
        Paint()..color = color,
      )
      ..drawOval(
        Rect.fromCenter(
          center: rect.center,
          width: size.width * 0.44,
          height: size.height * 0.28,
        ),
        white,
      );
  }

  @override
  bool shouldRepaint(_BackPainter old) => old.color != color;
}

/// Grande colline claire sous la table.
class _HillPainter extends CustomPainter {
  const _HillPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas
      ..save()
      // Le panneau du bas a des coins arrondis : la colline passe dessous.
      ..clipRect(Rect.fromLTRB(0, 0, w + 60, h + 60))
      ..drawOval(
        Rect.fromLTRB(-0.35 * w, 0.3 * h, 1.35 * w, 1.6 * h),
        Paint()..color = Color.lerp(color, Colors.white, 0.34)!,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_HillPainter old) => old.color != color;
}
