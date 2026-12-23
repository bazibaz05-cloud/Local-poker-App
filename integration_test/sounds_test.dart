// Charge tous les sons de l'appli et en joue un jusqu'au bout, avec le vrai
// lecteur du système. Il faut une sortie audio.
//
//   flutter test integration_test/sounds_test.dart -d windows

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:poker_local/app/sound/sfx.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const patience = Duration(seconds: 20);

  testWidgets('tous les sons se chargent', (tester) async {
    await tester.runAsync(() async {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final sounds = manifest.listAssets().where(
        (a) => a.startsWith('assets/sounds/'),
      );
      expect(sounds, contains('assets/${Sfx.assetOf('chip_place_1')}'));
      for (final asset in sounds) {
        final player = AudioPlayer();
        try {
          await player
              .setSource(AssetSource(asset.substring('assets/'.length)))
              .timeout(patience);
        } finally {
          await player.dispose();
        }
      }
    });
  });

  testWidgets('un son est joué jusqu’au bout', (tester) async {
    await tester.runAsync(() async {
      final player = AudioPlayer();
      final done = player.onPlayerComplete.first;
      try {
        await player
            .play(AssetSource(Sfx.assetOf('pot_win')))
            .timeout(patience);
        await done.timeout(patience);
      } finally {
        await player.dispose();
      }
    });
  });
}
