import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../app/web/browser_link.dart';
import '../../app/widgets/desktop.dart';
import '../../network/network.dart';
import '../table/cards/playing_card.dart';

/// Accueil : créer, rejoindre, reprendre, réglages (et démo en debug).
class HomeScreen extends ConsumerWidget {
  /// Crée l'écran.
  const HomeScreen({super.key, this.showDemo = kDebugMode || kIsWeb});

  /// Affiche « Partie de démonstration » (versions de debug et navigateur).
  final bool showDemo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedSessionProvider);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
              children: [
                const _Logo(),
                const SizedBox(height: 12),
                Text(
                  Textes.appName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  Textes.homeTagline,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: 36),
                if (saved != null) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.replay),
                    label: Text('${Textes.resumeGame} (${saved.pseudo})'),
                    onPressed: () => _resume(context, ref, saved),
                  ),
                  const SizedBox(height: 14),
                ],
                // Un navigateur ne peut pas accueillir de joueurs.
                if (!kIsWeb) ...[
                  FilledButton.icon(
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text(Textes.createTable),
                    onPressed: () =>
                        Navigator.pushNamed(context, Routes.create),
                  ),
                  const SizedBox(height: 14),
                ],
                if (!kIsWeb || servedByHost) ...[
                  FilledButton.tonalIcon(
                    icon: Icon(
                      isDesktop || kIsWeb ? Icons.login : Icons.qr_code_scanner,
                    ),
                    label: const Text(Textes.joinTable),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(64, minActionButtonHeight),
                    ),
                    onPressed: () => Navigator.pushNamed(context, Routes.join),
                  ),
                  const SizedBox(height: 14),
                ],
                if (kIsWeb) ...[
                  Text(
                    servedByHost
                        ? Textes.browserCreateHint
                        : Textes.browserJoinHint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 14),
                ],
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: _SmallButton(
                        icon: Icons.style,
                        label: Textes.designTitle,
                        route: Routes.design,
                      ),
                    ),
                    Expanded(
                      child: _SmallButton(
                        icon: Icons.face,
                        label: Textes.styleTitle,
                        route: Routes.style,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: _SmallButton(
                        icon: Icons.settings,
                        label: Textes.settings,
                        route: Routes.settings,
                      ),
                    ),
                    Expanded(
                      child: _SmallButton(
                        icon: Icons.history,
                        label: Textes.history,
                        route: Routes.history,
                      ),
                    ),
                  ],
                ),
                if (showDemo) ...[
                  const SizedBox(height: 28),
                  TextButton.icon(
                    icon: const Icon(Icons.smart_toy_outlined),
                    label: const Text(
                      '${Textes.demoGame}\n${Textes.demoHint}',
                      textAlign: TextAlign.center,
                    ),
                    onPressed: () => _demo(context, ref),
                  ),
                ],
                const SizedBox(height: 32),
                const Text(
                  Textes.fakeChips,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _resume(BuildContext context, WidgetRef ref, SavedSession saved) {
    unawaited(
      ref
          .read(sessionProvider.notifier)
          .resumeSaved(saved)
          .catchError((Object _) {}),
    );
    unawaited(Navigator.pushNamed(context, Routes.session));
  }

  void _demo(BuildContext context, WidgetRef ref) {
    final pseudo = ref.read(settingsProvider).lastPseudo;
    unawaited(
      ref
          .read(sessionProvider.notifier)
          .startDemo(pseudo: pseudo.isEmpty ? 'Moi' : pseudo)
          .catchError((Object e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text('$e')));
            }
          }),
    );
    unawaited(Navigator.pushNamed(context, Routes.session));
  }
}

/// Bouton d'une demi-largeur qui ouvre un écran.
class _SmallButton extends StatelessWidget {
  const _SmallButton({
    required this.icon,
    required this.label,
    required this.route,
  });

  final IconData icon;
  final String label;
  final String route;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: Icon(icon),
    label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    style: OutlinedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 10),
    ),
    onPressed: () => Navigator.pushNamed(context, route),
  );
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 110,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Transform.rotate(
            angle: -0.16,
            alignment: Alignment.bottomCenter,
            child: PlayingCardView.code('As', width: 62),
          ),
          Transform.rotate(
            angle: 0.16,
            alignment: Alignment.bottomCenter,
            child: PlayingCardView.code('Ah', width: 62),
          ),
        ],
      ),
    ),
  );
}
