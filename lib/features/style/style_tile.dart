import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../network/protocol/player_style.dart';
import 'style_view.dart';

/// Ligne qui montre mon personnage et ouvre la personnalisation.
class StyleTile extends ConsumerWidget {
  /// Crée la ligne.
  const StyleTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(settingsProvider.select((s) => s.style));
    return ListTile(
      leading: style == null
          ? const Icon(Icons.face)
          : FaceView(style, width: 36),
      title: const Text(Textes.styleTitle),
      subtitle: const Text(Textes.styleHint),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.pushNamed(context, Routes.style),
    );
  }
}

/// Rond d'un joueur : son visage s'il l'a choisi, sinon [fallback].
class PlayerBadge extends StatelessWidget {
  /// Crée le rond.
  const PlayerBadge({
    required this.style,
    required this.fallback,
    required this.background,
    this.foreground,
    this.radius = 20,
    super.key,
  });

  /// Apparence choisie.
  final PlayerStyle? style;

  /// Texte sans apparence choisie.
  final String fallback;

  /// Fond.
  final Color background;

  /// Couleur du texte.
  final Color? foreground;

  /// Rayon.
  final double radius;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: radius,
    backgroundColor: background,
    foregroundColor: foreground,
    child: switch (style) {
      final style? => ClipOval(
        child: SizedBox.square(
          dimension: radius * 2,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FaceView(style, width: radius * 1.6),
          ),
        ),
      ),
      null => Text(
        fallback,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    },
  );
}
