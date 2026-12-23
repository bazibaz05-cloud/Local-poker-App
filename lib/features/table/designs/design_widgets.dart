import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../../app/textes.dart';
import '../../../network/network.dart';
import '../../style/style_view.dart';
import '../bet_sizing.dart';
import '../cards/suit_shapes.dart';
import 'design_model.dart';

/// Noir ou blanc, le plus lisible sur [background].
Color inkOn(Color background, {Color dark = const Color(0xFF111214)}) =>
    background.computeLuminance() > 0.25 ? dark : Colors.white;

/// Rang d'une carte en français : V, D, R, et 10 en toutes lettres.
String rankLabel(Rank rank) => switch (rank) {
  Rank.jack => 'V',
  Rank.queen => 'D',
  Rank.king => 'R',
  _ => rank.display,
};

/// Couleur d'une enseigne sur une carte blanche.
Color suitColor(Suit suit, {required bool fourColors, Color? black}) =>
    switch (suit) {
      Suit.hearts => const Color(0xFFD3172C),
      Suit.diamonds =>
        fourColors ? const Color(0xFF1658D6) : const Color(0xFFD3172C),
      Suit.clubs when fourColors => const Color(0xFF0B7A3E),
      _ => black ?? const Color(0xFF111214),
    };

/// Mesures d'un écran de design : l'unité [em] suit la hauteur, comme la
/// taille du texte des maquettes.
final class DesignFrame {
  /// Crée les mesures pour un écran de taille [size].
  factory DesignFrame(Size size, {double scale = 1}) {
    final landscape = size.width >= size.height;
    final em = landscape
        ? (size.height * 0.041).clamp(10.0, 19.0)
        : min(size.height * 0.0195, size.width * 0.043).clamp(10.0, 17.0);
    return DesignFrame._(size, em * scale, landscape);
  }

  const DesignFrame._(this.size, this.em, this.landscape);

  /// Taille de l'écran.
  final Size size;

  /// Taille du texte de base.
  final double em;

  /// Écran plus large que haut.
  final bool landscape;
}

/// Construit un design d'après la taille disponible.
class DesignLayout extends StatelessWidget {
  /// Crée la mise en page.
  const DesignLayout({
    required this.style,
    required this.builder,
    this.scale = 1,
    super.key,
  });

  /// Style du texte de base (sa taille est donnée par l'écran).
  final TextStyle style;

  /// Échelle de la police.
  final double scale;

  /// Construit le contenu.
  final Widget Function(BuildContext context, DesignFrame frame) builder;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.1,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final frame = DesignFrame(constraints.biggest, scale: scale);
        return DefaultTextStyle(
          style: style.copyWith(fontSize: frame.em),
          child: builder(context, frame),
        );
      },
    ),
  );
}

/// Texte sur une ligne, réduit s'il manque de place.
class FitText extends StatelessWidget {
  /// Crée le texte.
  const FitText(
    this.text, {
    this.style,
    this.alignment = Alignment.center,
    super.key,
  });

  /// Texte.
  final String text;

  /// Style.
  final TextStyle? style;

  /// Position dans la place disponible.
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alignment,
    child: Text(text, style: style, maxLines: 1),
  );
}

/// Symbole d'une enseigne, dessiné.
class SuitIcon extends StatelessWidget {
  /// Crée le symbole.
  const SuitIcon(
    this.suit, {
    required this.size,
    required this.color,
    super.key,
  });

  /// Enseigne.
  final Suit suit;

  /// Côté.
  final double size;

  /// Couleur.
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _SuitPainter(suit, color));
}

class _SuitPainter extends CustomPainter {
  const _SuitPainter(this.suit, this.color);

  final Suit suit;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => paintSuit(
    canvas,
    suit,
    Offset.zero & size,
    Paint()
      ..color = color
      ..isAntiAlias = true,
  );

  @override
  bool shouldRepaint(_SuitPainter old) =>
      old.suit != suit || old.color != color;
}

/// Carte plate des designs : grand rang, enseigne dessous.
class FlatCard extends StatelessWidget {
  /// Carte face visible.
  const FlatCard({
    required Card this.card,
    required this.width,
    required this.radius,
    this.fourColors = false,
    this.edge,
    this.highlight,
    this.dimmed = false,
    this.shadow = false,
    super.key,
  }) : slot = null,
       back = null;

  /// Emplacement vide, au trait de couleur [slot].
  const FlatCard.empty({
    required this.width,
    required this.radius,
    required Color this.slot,
    super.key,
  }) : card = null,
       fourColors = false,
       edge = null,
       highlight = null,
       dimmed = false,
       shadow = false,
       back = null;

  /// Dos, dessiné par [back], ou celui de [style] s'il est donné.
  FlatCard.back({
    required this.width,
    required this.radius,
    required Widget back,
    PlayerStyle? style,
    super.key,
  }) : back = style == null ? back : StyledBack(style),
       card = null,
       fourColors = false,
       edge = null,
       highlight = null,
       dimmed = false,
       shadow = false,
       slot = null;

  /// Carte.
  final Card? card;

  /// Largeur (hauteur : 7/5).
  final double width;

  /// Arrondi.
  final double radius;

  /// Quatre couleurs.
  final bool fourColors;

  /// Trait du bord.
  final Color? edge;

  /// Liseré d'une carte du combo.
  final Color? highlight;

  /// Assombrie (hors du combo).
  final bool dimmed;

  /// Ombre courte.
  final bool shadow;

  /// Trait d'un emplacement vide.
  final Color? slot;

  /// Dessin du dos.
  final Widget? back;

  @override
  Widget build(BuildContext context) {
    final c = card;
    final height = width * 1.4;
    final border = BorderRadius.circular(min(radius, width * 0.2));
    if (c == null) {
      final drawing = back;
      return SizedBox(
        width: width,
        height: height,
        child: drawing == null
            ? DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: border,
                  border: Border.all(color: slot!, width: 1.5),
                ),
              )
            : Semantics(
                label: 'Carte cachée',
                child: ClipRRect(borderRadius: border, child: drawing),
              ),
      );
    }
    final color = suitColor(c.suit, fourColors: fourColors);
    return Semantics(
      label: highlight == null ? c.labelFr : '${c.labelFr}, dans le combo',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dimmed ? const Color(0xFFCCCCCC) : Colors.white,
          borderRadius: border,
          border: edge == null ? null : Border.all(color: edge!, width: 1.5),
          boxShadow: [
            if (highlight case final h?)
              BoxShadow(color: h, spreadRadius: width * 0.07),
            if (shadow && highlight == null)
              BoxShadow(
                color: const Color(0x38000000),
                offset: Offset(0, width * 0.05),
              ),
          ],
        ),
        child: SizedBox(
          width: width,
          height: height,
          child: MediaQuery.withNoTextScaling(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  rankLabel(c.rank),
                  style: TextStyle(
                    fontSize: width * 0.62,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    letterSpacing: c.rank == Rank.ten ? -width * 0.05 : 0,
                    color: color,
                  ),
                ),
                SizedBox(height: width * 0.05),
                SuitIcon(c.suit, size: width * 0.44, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Œil : ce joueur regarde ses cartes.
class EyeIcon extends StatelessWidget {
  /// Crée l'œil.
  const EyeIcon({required this.size, this.color, super.key});

  /// Taille.
  final double size;

  /// Couleur (celle du texte par défaut).
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: Textes.looksAtCards,
    child: Icon(
      Icons.visibility_outlined,
      size: size,
      color: color ?? DefaultTextStyle.of(context).style.color,
    ),
  );
}

/// Zone qui lève mes cartes tant qu'elle est touchée.
class LookArea extends StatelessWidget {
  /// Crée la zone.
  const LookArea({required this.model, required this.child, super.key});

  /// Modèle.
  final DesignModel model;

  /// Contenu.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cards = model.ui.myCards;
    if (cards == null) return child;
    return Semantics(
      button: true,
      label: model.raised
          ? 'Vos cartes : ${cards.map((c) => c.labelFr).join(', ')}'
          : 'Vos cartes, cachées',
      // Un lecteur d'écran ne sait pas maintenir : il active, puis désactive.
      hint: model.looking ? 'Activer pour cacher' : 'Activer pour voir',
      onTap: () => model.actions.look(looking: !model.looking),
      excludeSemantics: true,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => model.actions.look(looking: true),
        onPointerUp: (_) => model.actions.look(looking: false),
        onPointerCancel: (_) => model.actions.look(looking: false),
        child: child,
      ),
    );
  }
}

/// Mes deux cartes, à demi cachées derrière les boutons : quand je les
/// touche, elles grandissent, montent et s'écartent. À placer juste avant
/// une zone de boutons opaque, qui les recouvre.
class PeekHand extends StatelessWidget {
  /// Crée la main.
  const PeekHand({
    required this.model,
    required this.restWidth,
    required this.raisedWidth,
    required this.visible,
    required this.card,
    this.tuck = 24,
    this.duration = const Duration(milliseconds: 180),
    this.curve = Curves.easeOut,
    super.key,
  });

  /// Modèle.
  final DesignModel model;

  /// Largeur d'une carte au repos.
  final double restWidth;

  /// Largeur d'une carte levée.
  final double raisedWidth;

  /// Part visible au repos (0 à 1).
  final double visible;

  /// Dessine une carte (`null` : le dos) à la largeur donnée.
  final Widget Function(Card? card, double width) card;

  /// Longueur glissée sous les boutons.
  final double tuck;

  /// Durée du mouvement.
  final Duration duration;

  /// Rythme du mouvement.
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    final cards = model.ui.myCards;
    final up = model.raised;
    if (cards == null) {
      return SizedBox(width: double.infinity, height: restWidth * 0.3);
    }
    final faded = model.out && !up;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: up ? 1 : 0),
      duration: model.reducedMotion ? Duration.zero : duration,
      curve: curve,
      builder: (context, t, _) {
        final width = restWidth + (raisedWidth - restWidth) * t;
        final height = width * 1.4;
        final shown = visible + (1 - visible) * t;
        final spread = width * (0.28 + 0.25 * t);
        return LookArea(
          model: model,
          child: Opacity(
            opacity: faded ? 0.45 : 1,
            child: SizedBox(
              width: double.infinity,
              height: height * shown,
              child: ClipRect(
                clipper: _TuckClipper(tuck),
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    for (final (i, c) in cards.indexed)
                      Positioned(
                        top: 0,
                        child: Transform.translate(
                          offset: Offset(i == 0 ? -spread : spread, 0),
                          child: card(up ? c : null, width),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Laisse dépasser les cartes de [tuck] sous la zone, pas plus.
class _TuckClipper extends CustomClipper<Rect> {
  const _TuckClipper(this.tuck);

  final double tuck;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    -size.width,
    -size.height,
    2 * size.width,
    size.height + tuck,
  );

  @override
  bool shouldReclip(_TuckClipper old) => old.tuck != tuck;
}

/// Curseur du montant, avec ses raccourcis.
class AmountSlider extends StatelessWidget {
  /// Crée le curseur.
  const AmountSlider({
    required this.model,
    required this.color,
    this.track,
    super.key,
  });

  /// Modèle.
  final DesignModel model;

  /// Couleur du curseur.
  final Color color;

  /// Couleur du reste de la barre.
  final Color? track;

  @override
  Widget build(BuildContext context) {
    final request = model.request;
    if (request == null) return const SizedBox.shrink();
    final sizer = BetSizing(request.options);
    return SliderTheme(
      data: SliderThemeData(
        activeTrackColor: color,
        thumbColor: color,
        inactiveTrackColor: track ?? color.withValues(alpha: 0.3),
        overlayColor: color.withValues(alpha: 0.12),
        trackHeight: 6,
      ),
      child: Slider(
        value: sizer.positionOf(model.amount),
        semanticFormatterCallback: (t) =>
            '${model.chips(sizer.amountAt(t))} jetons',
        onChanged: sizer.max <= sizer.min
            ? null
            : (t) => model.actions.setAmount(sizer.amountAt(t)),
      ),
    );
  }
}

/// Raccourcis de mise des maquettes : demi-pot, pot, tapis.
List<({String label, VoidCallback onTap})> amountPresets(DesignModel model) {
  final request = model.request;
  if (request == null) return const [];
  final sizer = BetSizing(request.options);
  return [
    for (final (label, preset) in [
      ('1/2', BetPreset.half),
      ('Pot', BetPreset.pot),
      ('Max', BetPreset.allIn),
    ])
      (
        label: label,
        onTap: () {
          HapticFeedback.selectionClick();
          model.actions.setAmount(sizer.preset(preset));
        },
      ),
  ];
}

/// Menu de la table : design, réglages, pause, quitter.
class DesignMenu extends StatelessWidget {
  /// Crée le bouton du menu.
  const DesignMenu({
    required this.model,
    required this.color,
    this.size = 24,
    super.key,
  });

  /// Modèle.
  final DesignModel model;

  /// Couleur de l'icône.
  final Color color;

  /// Taille de l'icône.
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = model.commands;
    final t = model.table;
    return PopupMenuButton<VoidCallback>(
      tooltip: Textes.menu,
      padding: EdgeInsets.zero,
      icon: Icon(Icons.more_vert, color: color, size: size),
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        if (c.chooseDesign case final choose?)
          PopupMenuItem(value: choose, child: const Text(Textes.chooseDesign)),
        PopupMenuItem(
          value: c.settings,
          child: const Text(Textes.settingsTitle),
        ),
        if (c.history case final history?)
          PopupMenuItem(value: history, child: const Text(Textes.history)),
        if (c.players case final players?)
          PopupMenuItem(value: players, child: const Text(Textes.kickPlayer)),
        if (model.ui.isHost && !t.isOver)
          PopupMenuItem(
            value: () => t.paused ? c.resume() : c.pause(),
            child: Text(t.paused ? Textes.resume : Textes.pause),
          ),
        PopupMenuItem(
          value: c.quit,
          child: Text(model.ui.isHost ? Textes.closeTable : Textes.leaveTable),
        ),
      ],
    );
  }
}

/// Reconstruit son contenu à chaque changement des minuteurs.
class ClockBuilder extends StatelessWidget {
  /// Crée le constructeur.
  const ClockBuilder({required this.model, required this.builder, super.key});

  /// Modèle.
  final DesignModel model;

  /// Contenu.
  final Widget Function(BuildContext context, DesignClock clock) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: model.clock,
    builder: (context, clock, _) => builder(context, clock),
  );
}

/// Fine barre du temps restant pour le joueur du siège [seat] ; vide si ce
/// n'est pas à lui de parler.
class TurnBar extends StatelessWidget {
  /// Crée la barre.
  const TurnBar({
    required this.model,
    required this.seat,
    required this.color,
    this.height = 3,
    super.key,
  });

  /// Modèle.
  final DesignModel model;

  /// Siège.
  final int? seat;

  /// Couleur.
  final Color color;

  /// Épaisseur.
  final double height;

  @override
  Widget build(BuildContext context) {
    final s = seat;
    if (s == null || !model.isTurn(s)) return SizedBox(height: height);
    return ClockBuilder(
      model: model,
      builder: (context, clock) => Semantics(
        label: clock.turnSeconds == null
            ? null
            : '${clock.turnSeconds} secondes',
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: clock.turnFraction,
            child: ColoredBox(color: color),
          ),
        ),
      ),
    );
  }
}

/// Annonce lue par les lecteurs d'écran : mon tour, dernière action.
class DesignAnnouncer extends StatelessWidget {
  /// Crée l'annonce.
  const DesignAnnouncer({required this.model, super.key});

  /// Modèle.
  final DesignModel model;

  @override
  Widget build(BuildContext context) {
    final result = model.result;
    final text = model.request != null
        ? Textes.yourTurn
        : result != null
        ? '${result.title}, ${result.detail}'
        : model.table.phase == WirePhase.betting
        ? model.waitingText
        : '';
    return Semantics(
      liveRegion: true,
      label: text,
      child: const SizedBox.shrink(),
    );
  }
}

/// Adversaires en haut, table dans la place qui reste : les adversaires
/// prennent la hauteur voulue, dans la limite de [share].
class UpperArea extends StatelessWidget {
  /// Crée la zone, à placer dans une colonne.
  const UpperArea({
    required this.opponents,
    required this.gap,
    required this.middle,
    this.share = 0.6,
    super.key,
  });

  /// Adversaires.
  final Widget opponents;

  /// Espace entre les deux.
  final Widget gap;

  /// Pot et cartes communes.
  final Widget middle;

  /// Part maximale de la hauteur pour les adversaires.
  final double share;

  @override
  Widget build(BuildContext context) => Expanded(
    child: LayoutBuilder(
      builder: (context, constraints) => Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: constraints.maxHeight * share,
            ),
            child: opponents,
          ),
          gap,
          Expanded(child: middle),
        ],
      ),
    ),
  );
}
