import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';

/// Ligne qui rappelle le design choisi et ouvre le choix.
class DesignTile extends ConsumerWidget {
  /// Crée la ligne.
  const DesignTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(settingsProvider.select((s) => s.design));
    final design = chosen.allowed(
      beginnerDesigns: ref.watch(beginnerDesignsProvider),
    );
    return ListTile(
      leading: const Icon(Icons.style),
      title: const Text(Textes.designTitle),
      subtitle: Text(
        design == chosen
            ? design.label
            : '${design.label} (${chosen.label} : ${Textes.designBlocked})',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.pushNamed(context, Routes.design),
    );
  }
}
