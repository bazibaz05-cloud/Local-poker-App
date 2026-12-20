import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/settings/local_store.dart';
import 'app/settings/settings_controller.dart';
import 'app/sound/sound_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait verrouillé (la table est pensée pour un téléphone tenu droit).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final store = await PrefsStore.open();
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  // Sons préchargés au lancement (PLAN §9.7), sans retarder l'affichage.
  unawaited(container.read(soundServiceProvider).preload());
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const PokerLocalApp(),
    ),
  );
}
