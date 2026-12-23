import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../app/settings/table_design.dart';
import '../../../app/textes.dart';
import '../../../network/network.dart';
import 'design_model.dart';
import 'design_widgets.dart';
import 'help/combos.dart';
import 'help/odds.dart';
import 'minimal_design.dart' show lookHint, myNote;

/// Couleurs du débutant.
final class BeginnerTheme {
  /// Crée les couleurs.
  const BeginnerTheme(this.table, this.panel, this.accent);

  /// Table.
  final Color table;

  /// Fond des informations.
  final Color panel;

  /// Accent.
  final Color accent;

  /// Framboise, Lagon, Nuit, Craie.
  static const all = [
    BeginnerTheme(Color(0xFFB3134F), Color(0xFFFFFFFF), Color(0xFFFFD23F)),
    BeginnerTheme(Color(0xFF00758C), Color(0xFFFFFFFF), Color(0xFFFFB3C7)),
    BeginnerTheme(Color(0xFF43256B), Color(0xFF1D1330), Color(0xFF7FE3D0)),
    BeginnerTheme(Color(0xFFE9E4F5), Color(0xFFFFFFFF), Color(0xFFFF8A70)),
  ];

  static const _dark = Color(0xFF241020);

  /// Couleurs choisies.
  static BeginnerTheme of(DesignChoices choices) =>
      all[choices[DesignOption.beginnerTheme]];

  /// Texte sur la table.
  Color get onTable => inkOn(table, dark: _dark);

  /// Texte sur le panneau.
  Color get onPanel => inkOn(panel, dark: _dark);

  /// Texte sur l'accent.
  Color get onAccent => inkOn(accent, dark: _dark);

  /// Barres des probabilités : la couleur de la table si elle se voit.
  Color get bar {
    final a = table.computeLuminance();
    final b = panel.computeLuminance();
    return (max(a, b) + 0.05) / (min(a, b) + 0.05) > 2 ? table : accent;
  }

  /// Fond des barres.
  Color get dim => onPanel.withValues(alpha: 0.12);

  /// Fond des adversaires.
  Color get tile => Color.lerp(table, Colors.black, 0.38)!;
}

/// Design débutant : chances de gagner et de finir avec chaque combinaison.
class BeginnerDesign extends StatefulWidget {
  /// Crée le design.
  const BeginnerDesign({required this.model, super.key});

  /// Modèle.
  final DesignModel model;

  /// Lance le calcul des chances ; les tests le remplacent par un calcul
  /// immédiat.
  static FutureOr<Odds> Function(OddsQuery query) calculator = _inBackground;

  /// Calcul habituel, dans un autre isolat.
  static FutureOr<Odds> _inBackground(OddsQuery query) =>
      compute(computeOdds, query);

  @override
  State<BeginnerDesign> createState() => _BeginnerDesignState();
}

class _BeginnerDesignState extends State<BeginnerDesign> {
  String? _key;
  Odds? _odds;

  /// Combinaison dont le détail est ouvert.
  int? _open;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(BeginnerDesign old) {
    super.didUpdateWidget(old);
    if (old.model.table.handNumber != widget.model.table.handNumber) {
      _open = null;
    }
    _refresh();
  }

  void _refresh() {
    final m = widget.model;
    final hole = m.ui.myCards;
    final opponents = m.rivals;
    final board = m.table.board;
    final key = '${[...?hole, ...board].join()} $opponents';
    if (key == _key) return;
    // Nouvelles cartes : les anciennes chances ne veulent plus rien dire,
    // même si je suis couché. Un adversaire en moins les change à peine, on
    // les garde en attendant.
    if (_key?.split(' ').first != key.split(' ').first) {
      _odds = null;
      _key = null;
    }
    if (hole == null || m.out || m.ended || opponents == 0) return;
    _key = key;
    final result = BeginnerDesign.calculator((
      hole: hole,
      board: board,
      opponents: opponents,
      samples: 8000,
      seed: key.hashCode,
    ));
    if (result is Odds) {
      _odds = result;
    } else {
      unawaited(
        result.then((odds) {
          if (mounted && _key == key) setState(() => _odds = odds);
        }),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final theme = BeginnerTheme.of(model.choices);
    final hole = model.ui.myCards;
    final combo = hole == null ? null : MyCombo.of(hole, model.table.board);
    return DesignLayout(
      style: TextStyle(
        fontFamily: 'Lexend',
        color: theme.onPanel,
        height: 1.3,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
      scale: 0.96,
      builder: (context, frame) {
        final em = frame.em;
        final table = _Table(
          model: model,
          theme: theme,
          em: em,
          landscape: frame.landscape,
          combo: combo,
        );
        final info = Stack(
          children: [
            _Info(
              model: model,
              theme: theme,
              em: em,
              landscape: frame.landscape,
              odds: _odds,
              combo: combo,
              onOpen: (i) => setState(() => _open = i),
            ),
            if (_open case final open? when combo != null)
              Positioned.fill(
                child: _Detail(
                  model: model,
                  theme: theme,
                  em: em,
                  odds: _odds,
                  combo: combo,
                  index: open,
                  onClose: () => setState(() => _open = null),
                ),
              ),
          ],
        );
        final actions = _Actions(model: model, theme: theme, em: em);
        return ColoredBox(
          color: theme.panel,
          child: frame.landscape
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 112, child: table),
                    Expanded(
                      flex: 100,
                      child: Column(
                        children: [
                          Expanded(child: SingleChildScrollView(child: info)),
                          actions,
                        ],
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    Expanded(child: table),
                    info,
                    actions,
                  ],
                ),
        );
      },
    );
  }
}

/// Table : adversaires, pot et cartes communes, mes cartes et ma main.
class _Table extends StatelessWidget {
  const _Table({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
    required this.combo,
  });

  final DesignModel model;
  final BeginnerTheme theme;
  final double em;
  final bool landscape;
  final MyCombo? combo;

  @override
  Widget build(BuildContext context) {
    final featured = model.featured;
    // Mes cartes utiles, ou celles du gagnant une fois la main finie.
    final used = model.ended && featured != null
        ? featured.combo.used
        : model.out
        ? const <Card>{}
        : combo?.used ?? const <Card>{};
    final hole = model.ui.myCards;
    final seats = model.opponents;
    final columns = seats.length <= 3 ? 3 : 4;
    final width = (landscape ? 2.8 : 3.3) * em;
    final big = (landscape ? 3.4 : 4.2) * em;
    final board = model.table.board;
    Widget lifted(Card c, double w) => _LitCard(
      card: c,
      width: w,
      lit: used.contains(c),
      theme: theme,
      model: model,
    );
    final dim = TextStyle(color: theme.onTable);
    return DefaultTextStyle.merge(
      style: dim,
      child: CustomPaint(
        painter: _TablePainter(theme.table, top: 3 * em),
        child: Padding(
          padding: EdgeInsets.fromLTRB(0.8 * em, 0.2 * em, 0.8 * em, 0.9 * em),
          child: Column(
            children: [
              _TopLine(model: model, theme: theme, em: em),
              for (var row = 0; row * columns < seats.length; row++)
                Padding(
                  padding: EdgeInsets.only(bottom: 0.4 * em),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < columns; i++) ...[
                          if (i > 0) SizedBox(width: 0.4 * em),
                          Expanded(
                            child: row * columns + i < seats.length
                                ? _Tile(
                                    model: model,
                                    theme: theme,
                                    em: em,
                                    seat: seats[row * columns + i],
                                    minis: seats.length <= 4,
                                    used: used,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    children: [
                      SizedBox(height: 0.2 * em),
                      Text(
                        model.result?.title ??
                            '${Textes.pot} '
                                '${model.chips(model.table.potTotal)}',
                        style: TextStyle(
                          fontSize: 1.1 * em,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 0.5 * em),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < 5; i++)
                            Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 0.24 * em,
                              ),
                              child: i < board.length
                                  ? lifted(board[i], width)
                                  : FlatCard.empty(
                                      width: width,
                                      radius: 9,
                                      slot: theme.onTable.withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (model.me case final me?) ...[
                SizedBox(height: em),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (hole != null)
                      Opacity(
                        opacity: model.out && !model.raised ? 0.5 : 1,
                        child: Row(
                          children: [
                            for (final c in hole)
                              Padding(
                                padding: EdgeInsets.only(right: 0.5 * em),
                                child: lifted(c, big),
                              ),
                          ],
                        ),
                      ),
                    SizedBox(width: 0.5 * em),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (combo case final c?) ...[
                            const Text('Vous avez'),
                            Text(
                              c.name,
                              maxLines: 2,
                              style: TextStyle(
                                fontSize: 1.2 * em,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                              ),
                            ),
                          ] else
                            const Text(
                              'Vous',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          Text(
                            '${model.chips(me.stack)}'
                            '${model.inBigBlinds ? '' : ' jetons'}'
                            '${model.table.buttonSeat == me.seat ? ', donneur' : ''}',
                          ),
                          ClockBuilder(
                            model: model,
                            builder: (context, clock) => FitText(
                              _note(clock),
                              alignment: Alignment.centerLeft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Mes cartes sont toujours visibles ici : pas d'aide pour les lever.
  String _note(DesignClock clock) {
    final note = myNote(model, clock);
    return note == lookHint ? '' : note;
  }
}

class _TopLine extends StatelessWidget {
  const _TopLine({required this.model, required this.theme, required this.em});

  final DesignModel model;
  final BeginnerTheme theme;
  final double em;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 2.3 * em,
    child: Row(
      children: [
        Text(model.streetText),
        SizedBox(width: em),
        Expanded(
          child: ClockBuilder(
            model: model,
            builder: (context, clock) => FitText(
              model.headline(clock),
              alignment: Alignment.centerRight,
            ),
          ),
        ),
        DesignMenu(model: model, color: theme.onTable, size: 1.5 * em),
      ],
    ),
  );
}

/// Un adversaire.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.model,
    required this.theme,
    required this.em,
    required this.seat,
    required this.minis,
    required this.used,
  });

  final DesignModel model;
  final BeginnerTheme theme;
  final double em;
  final SeatState seat;

  /// Dessine aussi le dos des cartes (assez de place).
  final bool minis;
  final Set<Card> used;

  @override
  Widget build(BuildContext context) {
    final turn = model.isTurn(seat.seat);
    final cards = seat.cards;
    final width = 1.75 * em;
    final small = TextStyle(fontSize: 0.87 * em);
    return Opacity(
      opacity: DesignModel.isOut(seat) ? 0.6 : 1,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 0.3 * em, horizontal: 0.2 * em),
        decoration: BoxDecoration(
          color: theme.tile,
          borderRadius: BorderRadius.circular(0.9 * em),
          border: Border.all(
            color: turn ? theme.accent : Colors.transparent,
            width: 2,
          ),
        ),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          textAlign: TextAlign.center,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (model.table.buttonSeat == seat.seat)
                    Padding(
                      padding: EdgeInsets.only(right: 0.25 * em),
                      child: Semantics(
                        label: 'Donneur',
                        excludeSemantics: true,
                        child: CircleAvatar(
                          radius: 0.55 * em,
                          backgroundColor: Colors.white,
                          child: Text(
                            Textes.dealer,
                            style: TextStyle(
                              fontSize: 0.7 * em,
                              height: 1,
                              color: Colors.black,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  Flexible(
                    child: Text(
                      seat.pseudo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (model.isLooking(seat.seat))
                    Padding(
                      padding: EdgeInsets.only(left: 0.2 * em),
                      child: EyeIcon(size: 1.1 * em),
                    ),
                ],
              ),
              FitText(model.chips(seat.stack), style: small),
              if (cards != null || minis)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 0.2 * em),
                  child: SizedBox(
                    height: width * 1.4,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (cards != null)
                          for (final c in cards)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 1.5,
                              ),
                              child: _LitCard(
                                card: c,
                                width: width,
                                lit: used.contains(c),
                                theme: theme,
                                model: model,
                              ),
                            )
                        else if (seat.hasCards && !DesignModel.isOut(seat))
                          for (var i = 0; i < 2; i++)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 1.5,
                              ),
                              child: FlatCard.back(
                                width: width,
                                radius: 5,
                                back: _Stripes(theme.accent),
                                style: model.ui.styleOf(seat.seat),
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
              SizedBox(
                height: 1.15 * em,
                child: FitText(
                  turn ? 'Réfléchit' : model.noteOf(seat),
                  style: small,
                ),
              ),
              TurnBar(model: model, seat: seat.seat, color: theme.accent),
            ],
          ),
        ),
      ),
    );
  }
}

/// Carte, entourée et un peu levée si elle sert au combo.
class _LitCard extends StatelessWidget {
  const _LitCard({
    required this.card,
    required this.width,
    required this.lit,
    required this.theme,
    required this.model,
  });

  final Card card;
  final double width;
  final bool lit;
  final BeginnerTheme theme;
  final DesignModel model;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, lit ? -0.08 * width : 0),
    child: FlatCard(
      card: card,
      width: width,
      radius: 9,
      fourColors: model.fourColors,
      highlight: lit ? theme.accent : null,
      shadow: true,
    ),
  );
}

/// Chances de gagner et de finir avec chaque combinaison, ou résultat.
class _Info extends StatelessWidget {
  const _Info({
    required this.model,
    required this.theme,
    required this.em,
    required this.landscape,
    required this.odds,
    required this.combo,
    required this.onOpen,
  });

  final DesignModel model;
  final BeginnerTheme theme;
  final double em;
  final bool landscape;
  final Odds? odds;
  final MyCombo? combo;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final o = odds;
    final c = combo;
    // Toutes les cartes sont sorties : la main ne changera plus.
    double? chance(int i) => c != null && model.table.board.length == 5
        ? (c.rank.category.index == i ? 1 : 0)
        : o?.finals[i];
    final board = model.table.board.length;
    final result = model.result;
    String write(double p) => _writeOdds(model, p);
    Widget message(String title, String detail) => SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FitText(
            title,
            alignment: Alignment.centerLeft,
            style: TextStyle(
              fontSize: 1.4 * em,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
          FitText(detail, alignment: Alignment.centerLeft),
        ],
      ),
    );
    final head = result != null
        ? message(result.title, result.detail)
        : model.me?.status == SeatStatus.eliminated
        ? message(Textes.eliminated, Textes.youAreOut)
        : c == null
        ? message(
            model.ui.spectator ? Textes.spectator : 'En attente',
            'Vos chances apparaîtront avec vos cartes.',
          )
        : model.out
        ? message('Vous êtes couché', 'La main continue sans vous.')
        : _Win(
            theme: theme,
            em: em,
            text: o == null ? '…' : write(o.win),
            chance: o?.win ?? 0,
            opponents: model.rivals,
          );
    return Padding(
      padding: EdgeInsets.fromLTRB(1.1 * em, 0.8 * em, 1.1 * em, 0.2 * em),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: (landscape ? 3 : 3.9) * em,
            child: Align(alignment: Alignment.centerLeft, child: head),
          ),
          SizedBox(height: 0.3 * em),
          Text(
            board == 5
                ? 'Votre combinaison finale'
                : 'Vos chances de finir avec',
            style: TextStyle(fontSize: 0.87 * em),
          ),
          SizedBox(height: 0.2 * em),
          for (var i = 8; i >= 0; i--)
            _Line(
              theme: theme,
              em: em,
              lineHeight: (landscape ? 1.62 : 1.78) * em,
              name: combos[i].name,
              chance: chance(i),
              text: switch (chance(i)) {
                final p? => write(p),
                null => '',
              },
              current: c?.rank.category.index == i,
              onTap: c == null ? null : () => onOpen(i),
            ),
        ],
      ),
    );
  }
}

String _writeOdds(DesignModel model, double p) =>
    model.choices[DesignOption.odds] == 1 ? oddsFrequency(p) : oddsPercent(p);

class _Win extends StatelessWidget {
  const _Win({
    required this.theme,
    required this.em,
    required this.text,
    required this.chance,
    required this.opponents,
  });

  final BeginnerTheme theme;
  final double em;
  final String text;
  final double chance;
  final int opponents;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        '$text de chances de gagner contre $opponents '
        'adversaire${opponents > 1 ? 's' : ''}',
    excludeSemantics: true,
    child: Row(
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minWidth: 4.6 * em, maxWidth: 9 * em),
          child: FitText(
            text,
            alignment: Alignment.centerLeft,
            style: TextStyle(
              fontSize: (text.contains('sur') ? 1.6 : 2.5) * em,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
        SizedBox(width: 0.8 * em),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Bar(theme: theme, value: chance, height: 0.8 * em),
              SizedBox(height: 0.3 * em),
              FitText(
                'de chances de gagner contre $opponents '
                'adversaire${opponents > 1 ? 's' : ''}',
                alignment: Alignment.centerLeft,
                style: TextStyle(fontSize: 0.87 * em),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.theme,
    required this.value,
    required this.height,
    this.current = false,
  });

  final BeginnerTheme theme;
  final double value;
  final double height;
  final bool current;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height),
    child: SizedBox(
      width: double.infinity,
      height: height,
      child: ColoredBox(
        color: current ? const Color(0x33000000) : theme.dim,
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value.clamp(0, 1),
          child: ColoredBox(color: current ? theme.onAccent : theme.bar),
        ),
      ),
    ),
  );
}

/// Une combinaison et ses chances.
class _Line extends StatelessWidget {
  const _Line({
    required this.theme,
    required this.em,
    required this.lineHeight,
    required this.name,
    required this.chance,
    required this.text,
    required this.current,
    required this.onTap,
  });

  final BeginnerTheme theme;
  final double em;
  final double lineHeight;
  final String name;
  final double? chance;
  final String text;
  final bool current;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: current ? '$name, votre main actuelle, $text' : '$name, $text',
    excludeSemantics: true,
    onTap: onTap,
    child: Opacity(
      opacity: current || chance == null || chance! > 0 ? 1 : 0.6,
      child: Material(
        color: current ? theme.accent : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: lineHeight,
            child: DefaultTextStyle(
              style: DefaultTextStyle.of(context).style.copyWith(
                color: current ? theme.onAccent : theme.onPanel,
                fontWeight: current ? FontWeight.w600 : FontWeight.w400,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 0.5 * em),
                child: Row(
                  children: [
                    SizedBox(
                      width: 7.4 * em,
                      child: FitText(name, alignment: Alignment.centerLeft),
                    ),
                    SizedBox(width: 0.5 * em),
                    Expanded(
                      child: _Bar(
                        theme: theme,
                        value: chance ?? 0,
                        height: 0.55 * em,
                        current: current,
                      ),
                    ),
                    SizedBox(width: 0.5 * em),
                    SizedBox(
                      width: 5.2 * em,
                      child: FitText(text, alignment: Alignment.centerRight),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Explication d'une combinaison : exemple, cartes qui la donnent, chances.
class _Detail extends StatelessWidget {
  const _Detail({
    required this.model,
    required this.theme,
    required this.em,
    required this.odds,
    required this.combo,
    required this.index,
    required this.onClose,
  });

  final DesignModel model;
  final BeginnerTheme theme;
  final double em;
  final Odds? odds;
  final MyCombo combo;
  final int index;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final info = combos[index];
    final current = combo.rank.category.index;
    final board = model.table.board.length;
    final chance = odds?.finals[index] ?? 0;
    final outs = model.out || model.ended
        ? null
        : odds?.outs[HandCategory.values[index]];
    final chances = board == 5
        ? (index == current
              ? 'Toutes les cartes sont sorties.'
              : 'Vous ne l’avez pas dans cette main.')
        : chance > 0
        ? 'Chances de finir avec : ${_writeOdds(model, chance)}.'
        : index < current
        ? 'Vous avez déjà mieux.'
        : odds == null
        ? ''
        : 'Impossible avec les cartes sorties.';
    Widget card(Card c, double width, {bool lit = false}) => FlatCard(
      card: c,
      width: width,
      radius: 6,
      fourColors: model.fourColors,
      edge: const Color(0x44000000),
      highlight: lit ? theme.accent : null,
    );
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: info.name,
      child: ColoredBox(
        color: theme.panel,
        child: Padding(
          padding: EdgeInsets.fromLTRB(1.1 * em, 0.8 * em, 1.1 * em, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      info.name,
                      style: TextStyle(
                        fontSize: 1.35 * em,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: onClose,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.onPanel,
                      side: BorderSide(color: theme.onPanel, width: 2),
                      textStyle: DefaultTextStyle.of(context).style
                          .copyWith(fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: const Text('Fermer'),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: EdgeInsets.symmetric(vertical: 0.4 * em),
                  children: [
                    Text(info.long),
                    SizedBox(height: 0.6 * em),
                    Wrap(
                      spacing: 0.4 * em,
                      children: [
                        for (final (i, c) in info.cards.indexed)
                          card(c, 2.3 * em, lit: i < info.used),
                      ],
                    ),
                    SizedBox(height: 0.6 * em),
                    if (index == current)
                      const Text(
                        "C'est votre main actuelle.",
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    if (outs != null) ...[
                      Text(
                        '${outs.length > 1 ? '${outs.length} cartes vous la '
                                  'donnent' : '1 carte vous la donne'} dès la '
                        'prochaine, sur ${50 - board} cartes inconnues :',
                      ),
                      SizedBox(height: 0.4 * em),
                      Wrap(
                        spacing: 0.3 * em,
                        runSpacing: 0.3 * em,
                        children: [for (final c in outs) card(c, 1.9 * em)],
                      ),
                      SizedBox(height: 0.4 * em),
                    ],
                    Text(chances),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.model, required this.theme, required this.em});

  final DesignModel model;
  final BeginnerTheme theme;
  final double em;

  @override
  Widget build(BuildContext context) {
    final buttons = model.buttons;
    final height = max(46.0, 3.1 * em);
    return Padding(
      padding: EdgeInsets.fromLTRB(1.1 * em, 0.5 * em, 1.1 * em, 1.1 * em),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (model.sizing && model.request != null)
            SizedBox(
              height: 46,
              child: Row(
                children: [
                  for (final p in amountPresets(model))
                    Padding(
                      padding: EdgeInsets.only(right: 0.3 * em),
                      child: SizedBox(
                        width: 3.2 * em,
                        height: 40,
                        child: _Button(
                          label: p.label,
                          onTap: p.onTap,
                          theme: theme,
                        ),
                      ),
                    ),
                  Expanded(
                    child: AmountSlider(model: model, color: theme.bar),
                  ),
                ],
              ),
            ),
          SizedBox(
            width: double.infinity,
            height: height,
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
          ),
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
  final BeginnerTheme theme;
  final bool filled;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: Material(
      color: filled ? theme.onPanel : theme.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.onPanel, width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: FitText(
            label,
            style: DefaultTextStyle.of(context).style.copyWith(
              fontWeight: FontWeight.w600,
              color: filled ? theme.panel : theme.onPanel,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Dos rayé.
class _Stripes extends StatelessWidget {
  const _Stripes(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _StripesPainter(color),
    child: const SizedBox.expand(),
  );
}

class _StripesPainter extends CustomPainter {
  const _StripesPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final inner = (Offset.zero & size).deflate(3);
    canvas.clipRect(inner);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3;
    for (var x = -size.height; x < size.width; x += 6.5) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_StripesPainter old) => old.color != color;
}

/// Fond de la table : une grande ellipse qui dépasse en bas.
class _TablePainter extends CustomPainter {
  const _TablePainter(this.color, {required this.top});

  final Color color;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = color);
    final oval = Rect.fromLTRB(-90, top, size.width + 90, size.height + 140);
    canvas
      ..drawOval(oval, Paint()..color = Color.lerp(color, Colors.white, 0.1)!)
      ..drawOval(
        oval,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = Color.lerp(color, Colors.black, 0.18)!,
      );
  }

  @override
  bool shouldRepaint(_TablePainter old) => old.color != color || old.top != top;
}
