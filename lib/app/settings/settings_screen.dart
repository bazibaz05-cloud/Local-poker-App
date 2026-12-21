import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../textes.dart';
import 'app_settings.dart';
import 'settings_controller.dart';

/// Écran des réglages (persistés localement).
class SettingsScreen extends ConsumerWidget {
  /// Crée l'écran.
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          SwitchListTile(
            title: const Text(Textes.sound),
            value: settings.soundOn,
            onChanged: (v) => controller.update((s) => s.copyWith(soundOn: v)),
          ),
          ListTile(
            title: const Text(Textes.volume),
            enabled: settings.soundOn,
            subtitle: Slider(
              value: settings.volume,
              divisions: 10,
              label: '${(settings.volume * 100).round()} %',
              onChanged: settings.soundOn
                  ? (v) => controller.update((s) => s.copyWith(volume: v))
                  : null,
            ),
          ),
          SwitchListTile(
            title: const Text(Textes.allSoundsHere),
            subtitle: const Text(Textes.allSoundsHereHint),
            value: settings.allSoundsHere,
            onChanged: settings.soundOn
                ? (v) => controller.update((s) => s.copyWith(allSoundsHere: v))
                : null,
          ),
          const Divider(),
          SwitchListTile(
            title: const Text(Textes.vibrations),
            value: settings.vibrationsOn,
            onChanged: (v) =>
                controller.update((s) => s.copyWith(vibrationsOn: v)),
          ),
          SwitchListTile(
            title: const Text(Textes.reducedMotion),
            subtitle: const Text(Textes.reducedMotionHint),
            value: settings.reducedMotion,
            onChanged: (v) =>
                controller.update((s) => s.copyWith(reducedMotion: v)),
          ),
          const Divider(),
          const ListTile(
            title: Text(Textes.about),
            subtitle: Text(Textes.aboutText),
          ),
          const Divider(),
          ..._developer(settings, controller),
        ],
      ),
    );
  }

  /// Section « Développeur » : le mode, puis ses options s'il est activé.
  List<Widget> _developer(AppSettings settings, SettingsController controller) {
    return [
      SwitchListTile(
        title: const Text(Textes.developerMode),
        subtitle: const Text(Textes.developerModeHint),
        value: settings.developerMode,
        onChanged: (v) =>
            controller.update((s) => s.copyWith(developerMode: v)),
      ),
      if (settings.developerMode) ...[
        SwitchListTile(
          title: const Text(Textes.fastBots),
          subtitle: const Text(Textes.fastBotsHint),
          value: settings.fastBots,
          onChanged: (v) => controller.update((s) => s.copyWith(fastBots: v)),
        ),
        ListTile(
          title: const Text(Textes.demoBots),
          trailing: Text(Textes.botCount(settings.demoBots)),
          subtitle: Slider(
            value: settings.demoBots.toDouble(),
            min: AppSettings.minDemoBots.toDouble(),
            max: AppSettings.maxDemoBots.toDouble(),
            divisions: AppSettings.maxDemoBots - AppSettings.minDemoBots,
            label: Textes.botCount(settings.demoBots),
            semanticFormatterCallback: (v) => Textes.botCount(v.round()),
            onChanged: (v) =>
                controller.update((s) => s.copyWith(demoBots: v.round())),
          ),
        ),
      ],
    ];
  }
}
