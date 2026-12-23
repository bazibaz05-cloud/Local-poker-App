import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/table_design.dart';

/// Vrai sur un ordinateur : fenêtre redimensionnable, souris, pas de lecture
/// de QR code.
bool get isDesktop => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.linux ||
  TargetPlatform.macOS => true,
  _ => false,
};

/// Sur ordinateur, garde un écran de saisie à une largeur lisible, au milieu
/// de la fenêtre. Sans effet sur un téléphone.
class DesktopColumn extends StatelessWidget {
  /// Crée la colonne.
  const DesktopColumn({required this.child, super.key});

  /// Écran.
  final Widget child;

  @override
  Widget build(BuildContext context) => isDesktop
      ? ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: child,
            ),
          ),
        )
      : child;
}

/// Agrandissement de la table dans une fenêtre de taille [size].
///
/// Les designs sont mesurés pour un téléphone et plafonnent la taille du
/// texte : dans une grande fenêtre, on agrandit donc tout. Le réaliste
/// adapte déjà ses pixels à la fenêtre.
double desktopTableZoom(Size size, TableDesign design) {
  final base = switch (design) {
    TableDesign.realiste => size,
    // Tapis, cartes et boutons empilés : il lui faut de la hauteur.
    TableDesign.classique => const Size(900, 740),
    _ => const Size(900, 520),
  };
  return min(
    size.width / base.width,
    size.height / base.height,
  ).clamp(1.0, 3.0);
}

/// Sur ordinateur, agrandit la table avec la fenêtre.
class DesktopTableZoom extends StatelessWidget {
  /// Crée l'agrandissement.
  const DesktopTableZoom({
    required this.design,
    required this.child,
    super.key,
  });

  /// Design affiché.
  final TableDesign design;

  /// Table.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isDesktop) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final inner = size / desktopTableZoom(size, design);
        // Toujours les mêmes widgets, même sans agrandissement : l'état de
        // la table est gardé quand la fenêtre change de taille.
        return FittedBox(
          child: SizedBox.fromSize(
            size: inner,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(size: inner),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
