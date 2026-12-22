import 'dart:math';

import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../../app/format.dart';
import '../../../../app/textes.dart';
import '../design_model.dart';
import '../design_widgets.dart';
import '../help/combos.dart';
import 'saloon_stats.dart';
import 'scene_state.dart';

const _chalk = Color(0xFFE4ECE0);
const _soft = Color(0xFFA9BDB2);
const _yellow = Color(0xFFFFE08A);
const _slate = Color(0xFF23352F);
const _line = Color(0xFF7F968C);
const _wood = Color(0xFF7A4A2C);

/// Décroche le tableau noir du mur : mes chiffres, en grand.
Future<void> showStatsBoard(
  BuildContext context, {
  required SaloonStats stats,
  required DesignModel model,
  required VoidCallback onClear,
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    backgroundColor: _wood,
    shape: const RoundedRectangleBorder(),
    insetPadding: const EdgeInsets.all(14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Container(
        margin: const EdgeInsets.all(8),
        color: _slate,
        child: DefaultTextStyle(
          style: const TextStyle(
            fontFamily: 'VT323',
            fontSize: 21,
            height: 1.1,
            color: _chalk,
          ),
          child: _StatsBoard(stats: stats, model: model, onClear: onClear),
        ),
      ),
    ),
  ),
);

class _StatsBoard extends StatefulWidget {
  const _StatsBoard({
    required this.stats,
    required this.model,
    required this.onClear,
  });

  final SaloonStats stats;
  final DesignModel model;
  final VoidCallback onClear;

  @override
  State<_StatsBoard> createState() => _StatsBoardState();
}

class _StatsBoardState extends State<_StatsBoard> {
  bool _all = false;
  bool _sure = false;

  Widget _tab(String label, {required bool all}) {
    final on = _all == all;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        onTap: () => setState(() {
          _all = all;
          // Changer de face annule la demande d'effacement.
          _sure = false;
        }),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: on ? _yellow : _line,
                width: on ? 3 : 1,
              ),
            ),
          ),
          child: FitText(label, style: TextStyle(color: on ? _yellow : _soft)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          Expanded(child: _tab('Partie en cours', all: false)),
          Expanded(child: _tab('Toutes mes parties', all: true)),
          IconButton(
            tooltip: Textes.close,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close, color: _chalk),
          ),
        ],
      ),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _all ? _career() : _game(),
          ),
        ),
      ),
    ],
  );

  List<Widget> _game() {
    final m = widget.model;
    final c = widget.stats.current;
    final players = [
      for (final s in m.table.seats)
        (
          name: s.seat == m.ui.mySeat ? 'Vous' : s.pseudo,
          mine: s.seat == m.ui.mySeat,
          chips: s.status == SeatStatus.eliminated ? 0 : s.stack + s.bet,
          out: s.status == SeatStatus.eliminated,
        ),
    ]..sort((a, b) => b.chips.compareTo(a.chips));
    final top = players.fold(1, (n, p) => max(n, p.chips));
    return [
      if (c.history.length > 1) ...[
        const _Title('Vos jetons, main après main'),
        ChalkCurve(
          key: const ValueKey('partie'),
          values: c.history,
          base: c.history.first,
          unit: 'Main',
        ),
      ],
      const _Title('Classement'),
      for (final p in players)
        _BarRow(
          label: p.name,
          part: p.chips / top,
          value: p.out ? Textes.eliminated : _plain(formatChips(p.chips)),
          highlight: p.mine,
        ),
      if (c[Tally.hands] == 0)
        const Padding(
          padding: EdgeInsets.only(top: 14),
          child: Text(
            'Terminez une main pour voir vos premiers chiffres.',
            style: TextStyle(color: _soft),
          ),
        )
      else ...[
        const _Title('Cette partie'),
        _Tiles([
          ('${c[Tally.hands]}', 'mains'),
          ('${c[Tally.won]}', 'pots gagnés'),
          (_signed(c[Tally.net]), 'jetons depuis le départ'),
          (_plain(formatChips(c.biggestPot)), 'plus gros pot'),
          (
            '${c[Tally.showdownsWon]} / ${c[Tally.showdowns]}',
            'abattages gagnés',
          ),
          ('${c[Tally.allIns]}', 'tapis'),
          ('${c[Tally.knockouts]}', 'éliminés par vous'),
          (_duration(c[Tally.seconds]), 'de jeu'),
        ]),
        ..._best(c),
        ..._style(c),
      ],
    ];
  }

  List<Widget> _career() {
    final s = widget.stats;
    final o = s.all;
    if (o[Tally.hands] == 0) {
      return const [
        Text(
          'Terminez une main pour commencer votre historique.',
          style: TextStyle(color: _soft),
        ),
      ];
    }
    final running = s.current[Tally.hands] > 0 ? 1 : 0;
    final most = o.combos.fold(1, max);
    final taken = s.takenBy.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      if (s.balance.length > 1) ...[
        const _Title('Bilan de jetons, partie après partie'),
        ChalkCurve(
          key: const ValueKey('bilan'),
          values: s.balance,
          base: 0,
          unit: 'Partie',
        ),
      ],
      const _Title('En tout'),
      _Tiles([
        ('${s.finished + running}', 'parties'),
        ('${s.wins}', s.wins > 1 ? 'victoires' : 'victoire'),
        (
          s.ranked == 0
              ? '–'
              : (s.placeSum / s.ranked).toStringAsFixed(1).replaceAll('.', ','),
          'place moyenne',
        ),
        ('${o[Tally.hands]}', 'mains'),
        (_percent(o[Tally.won], o[Tally.hands]), 'de pots gagnés'),
        (
          _percent(o[Tally.showdownsWon], o[Tally.showdowns]),
          'des abattages gagnés',
        ),
        (_plain(formatChips(o.biggestPot)), 'plus gros pot'),
        ('${o[Tally.knockouts]}', 'joueurs éliminés'),
        ('${o[Tally.bluffs]}', 'pots volés sans montrer'),
        ('${o[Tally.allIns]}', 'tapis'),
        (_duration(o[Tally.seconds]), 'de jeu'),
        ('${o[Tally.whisky]} / ${o[Tally.puffs]}', 'whiskys / bouffées'),
      ]),
      ..._best(o),
      ..._style(o),
      const _Title("Vos mains à l'abattage"),
      if (o[Tally.showdowns] == 0)
        const Text(
          'Aucun abattage pour le moment.',
          style: TextStyle(color: _soft),
        )
      else
        for (final c in HandCategory.values.reversed)
          _BarRow(
            label: combos[c.index].name,
            part: o.combos[c.index] / most,
            value: '${o.combos[c.index]}',
          ),
      if (s.games.isNotEmpty) ...[
        const _Title('Dernières parties'),
        for (final g in s.games)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 62,
                  child: Text(
                    _date(g.at),
                    style: const TextStyle(color: _soft),
                  ),
                ),
                Expanded(
                  child: Text(switch (g.place) {
                    0 => 'Abandon',
                    1 => 'Victoire',
                    final p => '${p}e sur ${g.players}',
                  }),
                ),
                Text('${g.hands} main${g.hands > 1 ? 's' : ''}'),
              ],
            ),
          ),
      ],
      if (taken.isNotEmpty) ...[
        const _Title('Qui vous a emporté'),
        for (final e in taken)
          _BarRow(
            label: _creature(e.key),
            part: e.value / taken.first.value,
            value: '${e.value}',
          ),
      ],
      const SizedBox(height: 18),
      OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: _chalk,
          minimumSize: const Size.fromHeight(48),
          side: const BorderSide(color: _line),
          shape: const RoundedRectangleBorder(),
        ),
        onPressed: () {
          if (_sure) widget.onClear();
          setState(() => _sure = !_sure);
        },
        child: Text(
          _sure ? 'Appuyez encore pour tout effacer' : 'Effacer mes chiffres',
        ),
      ),
    ];
  }

  List<Widget> _best(StatSheet s) {
    if (s.best.length < 5) return const [];
    final rank = HandEvaluator.evaluate(s.best);
    return [
      const _Title('Meilleure main'),
      Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            comboName(rank),
            style: const TextStyle(color: _yellow, fontSize: 24),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final c in rank.cards.take(5))
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: FlatCard(card: c, width: 32, radius: 2),
                ),
            ],
          ),
        ],
      ),
    ];
  }

  List<Widget> _style(StatSheet s) {
    if (s[Tally.decisions] == 0) return const [];
    return [
      const _Title('Votre façon de jouer'),
      for (final (label, n, total) in [
        ('Mains jouées', s[Tally.played], s[Tally.hands]),
        ('Mises et relances', s[Tally.raises], s[Tally.decisions]),
        ('Mains passées', s[Tally.folded], s[Tally.hands]),
      ])
        _BarRow(
          label: label,
          part: total == 0 ? 0 : min(1, n / total),
          value: _percent(n, total),
        ),
    ];
  }
}

String _plain(String s) => s.replaceAll('\u202F', '\u00A0');

String _signed(int n) =>
    '${n > 0
        ? '+'
        : n < 0
        ? '−'
        : ''}${_plain(formatChips(n.abs()))}';

String _percent(int a, int b) => b == 0 ? '–' : '${(a / b * 100).round()} %';

String _duration(int seconds) {
  final m = seconds ~/ 60;
  if (m < 1) return '$seconds s';
  return m < 60 ? '$m min' : '${m ~/ 60} h ${'${m % 60}'.padLeft(2, '0')}';
}

String _date(int at) {
  final d = DateTime.fromMillisecondsSinceEpoch(at);
  return '${'${d.day}'.padLeft(2, '0')}/${'${d.month}'.padLeft(2, '0')}';
}

String _creature(Creature c) => switch (c) {
  Creature.saucer => 'Soucoupe',
  Creature.worm => 'Ver des sables',
  Creature.kraken => 'Kraken',
  Creature.flower => 'Monstre-fleur',
  Creature.rex => 'Dinosaure',
};

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Semantics(
      header: true,
      child: Text(text, style: const TextStyle(color: _yellow, fontSize: 24)),
    ),
  );
}

class _Tiles extends StatelessWidget {
  const _Tiles(this.tiles);

  final List<(String, String)> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth > 440 ? 4 : 2;
      final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (value, label) in tiles)
            SizedBox(
              width: width,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value, style: const TextStyle(fontSize: 30, height: 1)),
                  Text(
                    label,
                    style: const TextStyle(color: _soft, fontSize: 18),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _BarRow extends StatelessWidget {
  const _BarRow({
    required this.label,
    required this.part,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final double part;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final color = highlight ? _yellow : _chalk;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color),
            ),
          ),
          Expanded(
            flex: 5,
            child: Container(
              height: 10,
              color: const Color(0xFF2D433C),
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: part.clamp(0, 1),
                child: ColoredBox(color: color, child: const SizedBox.expand()),
              ),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              style: TextStyle(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

/// Courbe à la craie ; on la touche pour lire chaque point.
class ChalkCurve extends StatefulWidget {
  /// Crée la courbe.
  const ChalkCurve({
    required this.values,
    required this.base,
    required this.unit,
    super.key,
  });

  /// Valeurs, dans l'ordre.
  final List<int> values;

  /// Niveau de départ, en pointillés.
  final int base;

  /// Nom d'un point (« Main », « Partie »).
  final String unit;

  @override
  State<ChalkCurve> createState() => _ChalkCurveState();
}

class _ChalkCurveState extends State<ChalkCurve> {
  int? _picked;

  void _pick(double x, double width) {
    final n = widget.values.length - 1;
    final i = ((x - 4) / max(1, width - 8) * n).round().clamp(0, n);
    if (i != _picked) setState(() => _picked = i);
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.values;
    final i = _picked;
    final text = i == null || i >= values.length
        ? 'Maintenant : ${_plain(formatChips(values.last))}'
        : i == 0
        ? 'Départ : ${_plain(formatChips(values[0]))}'
        : '${widget.unit} $i : ${_plain(formatChips(values[i]))} jetons '
              '(${_signed(values[i] - values[i - 1])})';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _pick(d.localPosition.dx, constraints.maxWidth),
            onHorizontalDragUpdate: (d) =>
                _pick(d.localPosition.dx, constraints.maxWidth),
            child: Semantics(
              label: 'Courbe de ${values.first} à ${values.last}',
              child: CustomPaint(
                size: Size(constraints.maxWidth, 130),
                painter: _CurvePainter(values, widget.base, i),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(text, style: const TextStyle(color: _soft)),
      ],
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter(this.values, this.base, this.picked);

  final List<int> values;
  final int base;
  final int? picked;

  @override
  void paint(Canvas canvas, Size size) {
    final low = min(0, values.reduce(min));
    final high = max(low + 1, max(base, values.reduce(max)) * 1.06);
    final n = values.length;
    double x(int i) => 4 + (n > 1 ? i / (n - 1) : 0) * (size.width - 8);
    double y(num v) =>
        size.height - 8 - (v - low) / (high - low) * (size.height - 20);
    final axis = Paint()
      ..color = _chalk
      ..strokeWidth = 1.5;
    canvas
      ..drawLine(
        Offset(4, size.height - 6),
        Offset(size.width - 4, size.height - 6),
        axis,
      )
      ..drawLine(const Offset(4, 6), Offset(4, size.height - 6), axis);
    final dash = Paint()
      ..color = _line
      ..strokeWidth = 1.5;
    for (var u = 8.0; u < size.width - 8; u += 9) {
      canvas.drawLine(Offset(u, y(base)), Offset(u + 4, y(base)), dash);
    }
    final path = Path()..moveTo(x(0), y(values[0]));
    for (var i = 1; i < n; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = _yellow
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.5,
      )
      ..drawCircle(
        Offset(x(n - 1), y(values.last)),
        4,
        Paint()..color = _yellow,
      );
    final p = picked;
    if (p != null && p < n) {
      canvas
        ..drawLine(Offset(x(p), 6), Offset(x(p), size.height - 6), dash)
        ..drawCircle(Offset(x(p), y(values[p])), 4, Paint()..color = _chalk);
    }
  }

  @override
  bool shouldRepaint(_CurvePainter old) => true;
}
