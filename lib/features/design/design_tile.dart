import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';

/// Ligne qui rappelle le design choisi et ouvre le choix.
class DesignTile extends ConsumerWidget {
  /// Crée la ligne.
  const DesignTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
    leading: const Icon(Icons.style),
    title: const Text(Textes.designTitle),
    subtitle: Text(ref.watch(settingsProvider.select((s) => s.design)).label),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => Navigator.pushNamed(context, Routes.design),
  );
}
