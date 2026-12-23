import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../network/network.dart';

/// Texte court d'un geste, pour les designs qui ne le dessinent pas.
String gestureLabel(TableGesture gesture) => switch (gesture) {
  TableGesture.thumb => 'Pouce levé',
  TableGesture.wave => 'Salut !',
  TableGesture.drum => 'Tambourine',
  TableGesture.chip => 'Jongle',
  TableGesture.clap => 'Applaudit',
  TableGesture.fist => 'Coup de poing',
  TableGesture.smoke => 'Fume',
  TableGesture.drink => 'Boit',
  TableGesture.burp => 'Burp !',
};

/// Suit les gestes des joueurs : chacun reste affiché [shownFor], puis
/// s'efface. Ceux d'avant l'ouverture de l'écran ne sont pas montrés.
class GestureWatch extends StatefulWidget {
  /// Crée le suivi.
  const GestureWatch({
    required this.gestures,
    required this.builder,
    super.key,
  });

  /// Durée d'affichage d'un geste.
  static const shownFor = Duration(milliseconds: 2600);

  /// Dernier geste de chaque siège.
  final Map<int, SeatGesture> gestures;

  /// Construit la suite avec les gestes en cours.
  final Widget Function(BuildContext context, Map<int, TableGesture> current)
  builder;

  @override
  State<GestureWatch> createState() => _GestureWatchState();
}

class _GestureWatchState extends State<GestureWatch> {
  final _timers = <int, Timer>{};
  Map<int, TableGesture> _current = const {};

  @override
  void didUpdateWidget(GestureWatch old) {
    super.didUpdateWidget(old);
    for (final MapEntry(key: seat, value: g) in widget.gestures.entries) {
      if (old.gestures[seat]?.serial == g.serial) continue;
      _current = {..._current, seat: g.gesture};
      _timers.remove(seat)?.cancel();
      _timers[seat] = Timer(GestureWatch.shownFor, () {
        _timers.remove(seat);
        setState(() => _current = {..._current}..remove(seat));
      });
    }
  }

  @override
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _current);
}
