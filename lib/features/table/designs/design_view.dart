import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/settings/table_design.dart';
import '../../../app/theme.dart';
import '../effects/table_plan.dart';
import '../table_screen.dart';
import '../table_ui.dart';
import 'beginner_design.dart';
import 'console_design.dart';
import 'design_host.dart';
import 'design_model.dart';
import 'light_design.dart';
import 'minimal_design.dart';
import 'realistic/realistic_design.dart';

/// Couleur derrière le design (barre d'état, bords de l'écran).
Color designBackground(TableDesign design, DesignChoices choices) =>
    switch (design) {
      TableDesign.classique => AppColors.background,
      TableDesign.minimaliste => MinimalTheme.of(choices).background,
      TableDesign.console => ConsolePalette.of(choices).ground,
      TableDesign.debutant => BeginnerTheme.of(choices).table,
      TableDesign.debutantLight => LightTheme.of(choices).table,
      TableDesign.realiste => SaloonColors.background,
    };

/// Table dessinée par l'un des nouveaux designs.
class DesignView extends StatelessWidget {
  /// Crée la vue.
  const DesignView({
    required this.design,
    required this.ui,
    required this.commands,
    this.choices = const DesignChoices(),
    this.haptics = false,
    this.reducedMotion = false,
    this.onSound,
    this.saloon = const SaloonServices(),
    super.key,
  });

  /// Design (autre que le classique, dessiné par `TableBody`).
  final TableDesign design;

  /// État de la table.
  final TableUi ui;

  /// Commandes.
  final TableCommands commands;

  /// Réglages des designs.
  final DesignChoices choices;

  /// Vibrations activées.
  final bool haptics;

  /// Animations réduites.
  final bool reducedMotion;

  /// Son à jouer.
  final void Function(SoundCue cue)? onSound;

  /// Sons et statistiques du design réaliste.
  final SaloonServices saloon;

  @override
  Widget build(BuildContext context) => DesignHost(
    ui: ui,
    commands: commands,
    choices: choices,
    haptics: haptics,
    reducedMotion: reducedMotion,
    onSound: onSound == null ? null : _sound,
    builder: (context, model) => _build(model),
  );

  void _sound(SoundCue cue) {
    // Le réaliste a sa caisse enregistreuse pour mes gains.
    if (design == TableDesign.realiste &&
        cue.sfx == Sfx.potWin &&
        cue.seat == ui.mySeat) {
      return;
    }
    onSound?.call(cue);
  }

  Widget _build(DesignModel model) => switch (design) {
    TableDesign.console => ConsoleDesign(model: model),
    TableDesign.debutant => BeginnerDesign(model: model),
    TableDesign.debutantLight => LightDesign(model: model),
    TableDesign.realiste => RealisticDesign(model: model, services: saloon),
    _ => MinimalDesign(model: model),
  };
}

/// Laisse tourner l'écran tant qu'un design prévu pour les deux sens est
/// affiché ; le reste de l'appli reste en portrait.
class TableOrientation extends StatefulWidget {
  /// Crée le réglage.
  const TableOrientation({
    required this.design,
    required this.child,
    super.key,
  });

  /// Design affiché.
  final TableDesign design;

  /// Table.
  final Widget child;

  @override
  State<TableOrientation> createState() => _TableOrientationState();
}

class _TableOrientationState extends State<TableOrientation> {
  static const _portrait = [DeviceOrientation.portraitUp];
  static const _free = [
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ];

  @override
  void initState() {
    super.initState();
    _apply();
  }

  @override
  void didUpdateWidget(TableOrientation old) {
    super.didUpdateWidget(old);
    if (old.design != widget.design) _apply();
  }

  void _apply() => unawaited(
    SystemChrome.setPreferredOrientations(
      widget.design == TableDesign.classique ? _portrait : _free,
    ),
  );

  @override
  void dispose() {
    unawaited(SystemChrome.setPreferredOrientations(_portrait));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
