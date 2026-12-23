import 'dart:math';

import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../app/settings/table_design.dart';
import '../../../app/textes.dart';
import '../../../network/network.dart';
import '../../style/style_view.dart';
import 'design_model.dart';
import 'design_widgets.dart';
import 'minimal_design.dart';
import 'pixel_art.dart';

/// Palette de la console de poche.
final class ConsolePalette {
  /// Crée la palette.
  const ConsolePalette({
    required this.ground,
    required this.grid,
    required this.ink,
    required this.tiles,
    required this.mine,
    required this.pot,
    required this.negative,
    required this.primary,
    required this.raise,
    required this.backA,
    required this.backB,
    required this.slot,
    required this.slotEdge,
    this.night = false,
  });

  /// Fond.
  final Color ground;

  /// Grille du fond.
  final Color grid;

  /// Traits et texte.
  final Color ink;

  /// Fonds des adversaires.
  final List<Color> tiles;

  /// Ma ligne.
  final Color mine;

  /// Pot.
  final Color pot;

  /// Se coucher.
  final Color negative;

  /// Action principale.
  final Color primary;

  /// Relancer.
  final Color raise;

  /// Dos des cartes.
  final Color backA;

  /// Dos des cartes.
  final Color backB;

  /// Emplacement vide.
  final Color slot;

  /// Bord d'un emplacement vide.
  final Color slotEdge;

  /// Palette sombre.
  final bool night;

  /// Encre des cartes et des boutons clairs.
  static const dark = Color(0xFF1D1A3A);

  /// Prairie, Bonbon, Océan, Nuit.
  static const all = [
    ConsolePalette(
      ground: Color(0xFFA9DC6C),
      grid: Color(0x121D2B53),
      ink: Color(0xFF1D2B53),
      tiles: [
        Color(0xFFFFC4DC),
        Color(0xFFA9DCFF),
        Color(0xFFDCC6FF),
        Color(0xFFFFD08A),
      ],
      mine: Color(0xFFFFFBE0),
      pot: Color(0xFFFFE45C),
      negative: Color(0xFFF0506A),
      primary: Color(0xFFFFD23F),
      raise: Color(0xFF4D8DFF),
      backA: Color(0xFFE8455A),
      backB: Color(0xFFFFD0D6),
      slot: Color(0xFF8FC455),
      slotEdge: Color(0xFF6DA23B),
    ),
    ConsolePalette(
      ground: Color(0xFFFFA9C9),
      grid: Color(0x105A1A5E),
      ink: Color(0xFF4B1650),
      tiles: [
        Color(0xFFFFF2A0),
        Color(0xFFA8F0DC),
        Color(0xFFD8C4FF),
        Color(0xFFFFC69A),
      ],
      mine: Color(0xFFFFF6FB),
      pot: Color(0xFFFFF2A0),
      negative: Color(0xFFFF5A6E),
      primary: Color(0xFF66E0B8),
      raise: Color(0xFFA884FF),
      backA: Color(0xFF8A4BE0),
      backB: Color(0xFFFFD6EF),
      slot: Color(0xFFF58BB3),
      slotEdge: Color(0xFFD9659A),
    ),
    ConsolePalette(
      ground: Color(0xFF5FCBE6),
      grid: Color(0x120F2852),
      ink: Color(0xFF0F2852),
      tiles: [
        Color(0xFFFFB8A3),
        Color(0xFFFFF0A3),
        Color(0xFFC9F2B0),
        Color(0xFFE3D0FF),
      ],
      mine: Color(0xFFF2FDFF),
      pot: Color(0xFFFFD95A),
      negative: Color(0xFFFF6655),
      primary: Color(0xFFFFD23F),
      raise: Color(0xFF7BE06F),
      backA: Color(0xFFFF7A4D),
      backB: Color(0xFFFFF0D0),
      slot: Color(0xFF46B2CF),
      slotEdge: Color(0xFF2B8FAE),
    ),
    ConsolePalette(
      ground: Color(0xFF2A2154),
      grid: Color(0x0AFFFFFF),
      ink: Color(0xFFFFF3D4),
      tiles: [
        Color(0xFF8C2F6B),
        Color(0xFF2559A8),
        Color(0xFF1F7560),
        Color(0xFF94501F),
      ],
      mine: Color(0xFF453880),
      pot: Color(0xFFD63F5C),
      negative: Color(0xFFC93450),
      primary: Color(0xFFFFD23F),
      raise: Color(0xFF2F7DE0),
      backA: Color(0xFF1FB5A8),
      backB: Color(0xFF0E4F63),
      slot: Color(0xFF3A2F6E),
      slotEdge: Color(0xFF6355A8),
      night: true,
    ),
  ];

  /// Palette choisie.
  static ConsolePalette of(DesignChoices choices) =>
      all[choices[DesignOption.consolePalette]];

  /// Fond du joueur qui parle.
  Color get turn => night ? const Color(0xFFFFD23F) : ink;

  /// Texte du joueur qui parle.
  Color get onTurn => night ? dark : const Color(0xFFFFE45C);
}

/// La police pixel n'a pas l'espace fine : espace insécable à la place.
String _px(String text) => text.replaceAll('\u202F', '\u00A0');

/// Design « console de poche » : le minimaliste en pixel art.
class ConsoleDesign extends StatelessWidget {
  /// Crée le design.
  const ConsoleDesign({required this.model, super.key});

  /// Modèle.
  final DesignModel model;

  @override
  Widget build(BuildContext context) {
    final p = ConsolePalette.of(model.choices);
    return CustomPaint(
      painter: PixelPattern.grid(p.ground, p.grid),
      child: DesignLayout(
        scale: 0.8,
        style: TextStyle(
          fontFamily: 'PressStart2P',
          color: p.ink,
          height: 1.25,
        ),
        builder: (context, frame) {
          final em = frame.em;
          final up = model.raised;
          final gap = SizedBox(height: (up ? 0.5 : 0.9) * em);
          final info = _Info(model: model, palette: p, em: em);
          final opponents = _Opponents(model: model, palette: p, em: em);
          final middle = FittedBox(
            fit: BoxFit.scaleDown,
            child: _Middle(
              model: model,
              palette: p,
              em: em,
              landscape: frame.landscape,
            ),
          );
          final bottom = [
            _MeRow(model: model, palette: p, em: em),
            gap,
            if (!model.ui.spectator) ...[
              PeekHand(
                model: model,
                restWidth: frame.landscape
                    ? min(5 * em, frame.size.height * 0.17)
                    : min(6 * em, frame.size.width * 0.26),
                raisedWidth: frame.landscape
                    ? min(8 * em, frame.size.height * 0.23)
                    : min(10 * em, frame.size.width * 0.37),
                visible: 0.4,
                duration: const Duration(milliseconds: 200),
                curve: const _Steps(4),
                card: (card, width) => PixelCard(
                  card: card,
                  width: width,
                  palette: p,
                  fourColors: model.fourColors,
                  style: model.myStyle,
                ),
              ),
              gap,
            ],
            ColoredBox(
              color: p.ground,
              child: _Actions(model: model, palette: p, em: em),
            ),
          ];
          if (frame.landscape) {
            return Padding(
              padding: EdgeInsets.fromLTRB(1.4 * em, 0.3 * em, 1.4 * em, em),
              child: Column(
                children: [
                  info,
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(flex: 10, child: Center(child: opponents)),
                        SizedBox(width: 1.5 * em),
                        Expanded(
                          flex: 11,
                          child: Column(
                            children: [
                              Expanded(child: middle),
                              gap,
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
            padding: EdgeInsets.fromLTRB(
              1.1 * em,
              0.4 * em,
              1.1 * em,
              1.2 * em,
            ),
            child: Column(
              children: [
                info,
                UpperArea(opponents: opponents, gap: gap, middle: middle),
                gap,
                ...bottom,
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Mouvement par paliers, comme sur une vieille console.
class _Steps extends Curve {
  const _Steps(this.count);

  final int count;

  @override
  double transformInternal(double t) => (t * count).floor() / count;
}

/// Carte en pixels ; [card] nul pour le dos.
class PixelCard extends StatelessWidget {
  /// Crée la carte.
  const PixelCard({
    required this.card,
    required this.width,
    required this.palette,
    this.fourColors = false,
    this.style,
    super.key,
  });

  /// Mon apparence, pour le dos.
  final PlayerStyle? style;

  /// Carte, ou `null` pour le dos.
  final Card? card;

  /// Largeur.
  final double width;

  /// Palette.
  final ConsolePalette palette;

  /// Quatre couleurs.
  final bool fourColors;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final pixel = width < 40 ? 1.5 : 3.0;
    if (c == null) {
      return Semantics(
        label: 'Carte cachée',
        child: SizedBox(
          width: width,
          height: width * 1.4,
          child: PixelBox(
            color: palette.backA,
            border: ConsolePalette.dark,
            pixel: pixel,
            child: switch (style) {
              final style? => StyledBack(style),
              null => CustomPaint(
                painter: PixelPattern.checker(palette.backA, palette.backB),
                child: const SizedBox.expand(),
              ),
            },
          ),
        ),
      );
    }
    final color = switch (c.suit) {
      Suit.diamonds when fourColors => const Color(0xFF1658D6),
      Suit.clubs when fourColors => const Color(0xFF0B7A3E),
      Suit.hearts || Suit.diamonds => const Color(0xFFDC2545),
      _ => ConsolePalette.dark,
    };
    return Semantics(
      label: c.labelFr,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: width * 1.4,
        child: PixelBox(
          color: const Color(0xFFFFFDF2),
          border: ConsolePalette.dark,
          pixel: pixel,
          child: MediaQuery.withNoTextScaling(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: width * 0.56,
                  child: OverflowBox(
                    maxHeight: width,
                    child: Text(
                      rankLabel(c.rank),
                      style: TextStyle(
                        fontFamily: 'Jersey10',
                        fontSize: width * 0.86,
                        height: 1,
                        color: color,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: width * 0.09),
                PixelImage.mono(
                  PixelArt.suits[c.suit]!,
                  color: color,
                  width: width * 0.44,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.model, required this.palette, required this.em});

  final DesignModel model;
  final ConsolePalette palette;
  final double em;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 3 * em,
    child: Row(
      children: [
        Expanded(
          flex: 2,
          child: FitText(model.streetText, alignment: Alignment.centerLeft),
        ),
        SizedBox(width: em),
        Expanded(
          flex: 4,
          child: ClockBuilder(
            model: model,
            builder: (context, clock) => FitText(
              _px(
                model.levelUp == null
                    ? model.blindsText(clock)
                    : '${Textes.level} ${model.levelUp!.index + 1} !',
              ),
              alignment: Alignment.centerRight,
            ),
          ),
        ),
        DesignMenu(model: model, color: palette.ink, size: 1.8 * em),
      ],
    ),
  );
}

class _Opponents extends StatelessWidget {
  const _Opponents({
    required this.model,
    required this.palette,
    required this.em,
  });

  final DesignModel model;
  final ConsolePalette palette;
  final double em;

  @override
  Widget build(BuildContext context) {
    final seats = model.opponents;
    final rows = (seats.length / 2).ceil();
    return LayoutBuilder(
      builder: (context, constraints) {
        final gap = 0.6 * em;
        final wanted = (model.raised ? 5.0 : 6.6) * em;
        final available =
            (constraints.maxHeight - gap * max(0, rows - 1)) / max(1, rows);
        final height = max(1.0, min(wanted, available));
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var r = 0; r < rows; r++) ...[
              if (r > 0) SizedBox(height: gap),
              SizedBox(
                height: height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = r * 2; i < r * 2 + 2; i++) ...[
                      if (i.isOdd) SizedBox(width: gap),
                      Expanded(
                        child: i < seats.length
                            ? _Tile(
                                model: model,
                                palette: palette,
                                em: em,
                                seat: seats[i],
                                color: palette.tiles[i % 4],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.model,
    required this.palette,
    required this.em,
    required this.seat,
    required this.color,
  });

  final DesignModel model;
  final ConsolePalette palette;
  final double em;
  final SeatState seat;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final turn = model.isTurn(seat.seat);
    final out = DesignModel.isOut(seat);
    final ink = turn ? palette.onTurn : palette.ink;
    final cards = seat.cards;
    return PixelBox(
      color: turn
          ? palette.turn
          : out
          ? palette.slot
          : color,
      border: out ? palette.slotEdge : palette.ink,
      padding: EdgeInsets.symmetric(horizontal: 0.5 * em, vertical: 0.35 * em),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink),
        child: LayoutBuilder(
          builder: (context, box) {
            final face = min(3.2 * em, box.maxHeight);
            return Row(
              children: [
                Opacity(
                  opacity: out ? 0.5 : 1,
                  child: FaceView(model.ui.personOf(seat.seat), width: face),
                ),
                SizedBox(width: 0.6 * em),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _Name(
                          model: model,
                          seat: seat,
                          em: em,
                          ink: ink,
                          paper: turn ? palette.turn : color,
                        ),
                        SizedBox(height: 0.35 * em),
                        Text(_px(model.chips(seat.stack))),
                        SizedBox(height: 0.35 * em),
                        if (cards != null)
                          Row(
                            children: [
                              for (final c in cards)
                                Padding(
                                  padding: EdgeInsets.only(right: 0.2 * em),
                                  child: PixelCard(
                                    card: c,
                                    width: 2 * em,
                                    palette: palette,
                                    fourColors: model.fourColors,
                                  ),
                                ),
                            ],
                          )
                        else if (turn)
                          SizedBox(
                            width: 8 * em,
                            child: TurnBar(
                              model: model,
                              seat: seat.seat,
                              color: ink,
                              height: em,
                            ),
                          )
                        else
                          Text(
                            _px(model.noteOf(seat)),
                            style: TextStyle(fontSize: 0.8 * em),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name({
    required this.model,
    required this.seat,
    required this.em,
    required this.ink,
    required this.paper,
  });

  final DesignModel model;
  final SeatState seat;
  final double em;
  final Color ink;
  final Color paper;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(seat.seat == model.ui.mySeat ? 'Vous' : seat.pseudo, maxLines: 1),
      if (model.table.buttonSeat == seat.seat)
        Container(
          margin: EdgeInsets.only(left: 0.4 * em),
          padding: EdgeInsets.fromLTRB(0.25 * em, 0.15 * em, 0.1 * em, 0),
          color: ink,
          child: Text(
            Textes.dealer,
            semanticsLabel: 'Donneur',
            style: TextStyle(color: paper, height: 1.1),
          ),
        ),
      if (model.isLooking(seat.seat))
        Padding(
          padding: EdgeInsets.only(left: 0.4 * em),
          child: Semantics(
            label: Textes.looksAtCards,
            child: PixelImage.mono(PixelArt.eye, color: ink, width: 1.6 * em),
          ),
        ),
    ],
  );
}

class _Middle extends StatelessWidget {
  const _Middle({
    required this.model,
    required this.palette,
    required this.em,
    required this.landscape,
  });

  final DesignModel model;
  final ConsolePalette palette;
  final double em;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    final up = model.raised;
    final result = model.result;
    final board = model.table.board;
    final width = (landscape ? (up ? 2.9 : 3.9) : (up ? 3.5 : 4.8)) * em;
    final small = up || landscape;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PixelBox(
          color: palette.pot,
          border: palette.ink,
          padding: EdgeInsets.symmetric(
            horizontal: em,
            vertical: (small ? 0.35 : 0.7) * em,
          ),
          child: result != null
              ? ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 24 * em),
                  child: Column(
                    children: [
                      Text(
                        result.title,
                        style: TextStyle(fontSize: 1.35 * em),
                        textAlign: TextAlign.center,
                      ),
                      SizedBox(height: 0.4 * em),
                      Text(_px(result.detail), textAlign: TextAlign.center),
                    ],
                  ),
                )
              : Column(
                  children: [
                    const Text(Textes.pot),
                    SizedBox(height: 0.2 * em),
                    Text(
                      _px(model.chips(model.table.potTotal)),
                      style: TextStyle(fontSize: (small ? 1.5 : 2.6) * em),
                    ),
                  ],
                ),
        ),
        SizedBox(height: (up ? 0.4 : 0.8) * em),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 5; i++)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 0.2 * em),
                child: i < board.length
                    ? PixelCard(
                        card: board[i],
                        width: width,
                        palette: palette,
                        fourColors: model.fourColors,
                      )
                    : SizedBox(
                        width: width,
                        height: width * 1.4,
                        child: PixelBox(
                          color: palette.slot,
                          border: palette.slotEdge,
                          child: const SizedBox.expand(),
                        ),
                      ),
              ),
          ],
        ),
      ],
    );
  }
}

class _MeRow extends StatelessWidget {
  const _MeRow({required this.model, required this.palette, required this.em});

  final DesignModel model;
  final ConsolePalette palette;
  final double em;

  @override
  Widget build(BuildContext context) {
    final me = model.me;
    if (me == null) return const SizedBox.shrink();
    final sizing = model.sizing && model.request != null;
    return SizedBox(
      height: 3.6 * em,
      child: PixelBox(
        color: palette.mine,
        border: palette.ink,
        padding: EdgeInsets.symmetric(horizontal: (sizing ? 0.2 : 0.7) * em),
        child: Row(
          children: sizing
              ? [
                  for (final p in amountPresets(model))
                    _PixelButton(
                      label: p.label,
                      onTap: p.onTap,
                      width: 3.6 * em,
                      em: em,
                      color: palette.mine,
                      ink: palette.ink,
                      border: palette.ink,
                    ),
                  Expanded(
                    child: AmountSlider(model: model, color: palette.ink),
                  ),
                ]
              : [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: _Name(
                        model: model,
                        seat: me,
                        em: em,
                        ink: palette.ink,
                        paper: palette.ground,
                      ),
                    ),
                  ),
                  SizedBox(width: 0.6 * em),
                  Expanded(
                    flex: 2,
                    child: ClockBuilder(
                      model: model,
                      builder: (context, clock) => Text(
                        _px(myNote(model, clock)),
                        textAlign: TextAlign.right,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 0.75 * em, height: 1.4),
                      ),
                    ),
                  ),
                  SizedBox(width: 0.6 * em),
                  Text(
                    _px(model.chips(me.stack)),
                    style: TextStyle(fontSize: 1.2 * em),
                  ),
                ],
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.model,
    required this.palette,
    required this.em,
  });

  final DesignModel model;
  final ConsolePalette palette;
  final double em;

  @override
  Widget build(BuildContext context) {
    final buttons = model.buttons;
    final onStrong = palette.night ? Colors.white : ConsolePalette.dark;
    return SizedBox(
      width: double.infinity,
      height: max(46, 3.6 * em),
      child: Stack(
        children: [
          Positioned.fill(
            child: buttons.isEmpty
                ? PixelBox(
                    color: palette.mine,
                    border: palette.ink,
                    child: Center(child: FitText(_px(model.waitingText))),
                  )
                : Row(
                    children: [
                      for (final (i, b) in buttons.indexed) ...[
                        if (i > 0) SizedBox(width: 0.5 * em),
                        Expanded(
                          flex: b.wide ? 16 : 10,
                          child: _PixelButton(
                            label: b.label,
                            onTap: b.onTap,
                            em: em,
                            border: palette.ink,
                            color: switch (b.role) {
                              ButtonRole.negative => palette.negative,
                              ButtonRole.primary => palette.primary,
                              ButtonRole.raise => palette.raise,
                              ButtonRole.neutral => palette.mine,
                            },
                            ink: switch (b.role) {
                              ButtonRole.primary => ConsolePalette.dark,
                              ButtonRole.neutral => palette.ink,
                              _ => onStrong,
                            },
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

class _PixelButton extends StatelessWidget {
  const _PixelButton({
    required this.label,
    required this.onTap,
    required this.em,
    required this.color,
    required this.ink,
    required this.border,
    this.width,
  });

  final String label;
  final VoidCallback onTap;
  final double em;
  final Color color;
  final Color ink;
  final Color border;
  final double? width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: width,
        height: double.infinity,
        child: PixelBox(
          color: color,
          border: border,
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Center(
            child: Text(
              _px(label),
              textAlign: TextAlign.center,
              maxLines: 2,
              style: TextStyle(fontSize: 0.85 * em, color: ink, height: 1.2),
            ),
          ),
        ),
      ),
    ),
  );
}
