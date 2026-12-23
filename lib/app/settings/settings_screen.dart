import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/design/design_tile.dart';
import '../../features/style/style_tile.dart';
import '../sound/sfx.dart';
import '../sound/sound_kind.dart';
import '../sound/sound_service.dart';
import '../textes.dart';
import 'settings_controller.dart';

/// Écran des réglages (persistés localement).
class SettingsScreen extends ConsumerWidget {
  /// Crée l'écran.
  const SettingsScreen({super.key});

  void _tryOut(WidgetRef ref) {
    final volume = effectiveVolume(
      ref.read(settingsProvider),
      ref.read(ringerModeProvider),
    );
    // Le bouton d'essai juge du volume, même si les jetons sont coupés.
    if (volume != null) {
      ref.read(soundServiceProvider).play(Sfx.chipsStack, volume: volume);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          const DesignTile(),
          const StyleTile(),
          const Divider(),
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
              // Un jeton tinte, pour juger du volume choisi.
              onChangeEnd: (_) => _tryOut(ref),
            ),
            trailing: IconButton(
              tooltip: Textes.tryOutSound,
              icon: const Icon(Icons.play_arrow),
              onPressed: settings.soundOn ? () => _tryOut(ref) : null,
            ),
          ),
          if (defaultTargetPlatform == TargetPlatform.android)
            SwitchListTile(
              title: const Text(Textes.muteWithRinger),
              subtitle: const Text(Textes.muteWithRingerHint),
              value: settings.muteWithRinger,
              onChanged: settings.soundOn
                  ? (v) =>
                        controller.update((s) => s.copyWith(muteWithRinger: v))
                  : null,
            ),
          SwitchListTile(
            title: const Text(Textes.allSoundsHere),
            subtitle: const Text(Textes.allSoundsHereHint),
            value: settings.allSoundsHere,
            onChanged: settings.soundOn
                ? (v) => controller.update((s) => s.copyWith(allSoundsHere: v))
                : null,
          ),
          const _Heading(Textes.soundKinds),
          for (final kind in SoundKind.values)
            SwitchListTile(
              dense: true,
              title: Text(kind.label),
              subtitle: Text(kind.hint),
              value: !settings.mutedSounds.contains(kind),
              onChanged: settings.soundOn
                  ? (on) => controller.update(
                      (s) => s.copyWith(
                        mutedSounds: {
                          for (final k in SoundKind.values)
                            if (k == kind ? !on : s.mutedSounds.contains(k)) k,
                        },
                      ),
                    )
                  : null,
            ),
          const Divider(),
          SwitchListTile(
            title: const Text(Textes.vibrations),
            subtitle: const Text(
              kIsWeb ? Textes.vibrationsWebHint : Textes.vibrationsHint,
            ),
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
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}
