import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/router.dart';
import 'app/session/session_controller.dart';
import 'app/settings/local_store.dart';
import 'app/settings/settings_controller.dart';
import 'app/sound/sound_service.dart';
import 'app/web/browser_link.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Portrait verrouillé (la table est pensée pour un téléphone tenu droit).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // L'adresse de la page désigne la table : l'appli n'y touche pas.
  if (kIsWeb) setUrlStrategy(null);
  final store = await PrefsStore.open();
  final container = ProviderContainer(
    overrides: [localStoreProvider.overrideWithValue(store)],
  );
  // Sons préchargés au lancement (PLAN §9.7), sans retarder l'affichage.
  unawaited(container.read(soundServiceProvider).preload());
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: PokerLocalApp(
        // Arrivé par le QR code « Navigateur » : droit au pseudo, sauf si une
        // partie à cette table est à reprendre.
        initialRoute: opensOnJoin(SessionController.readSaved(store))
            ? Routes.join
            : Routes.home,
      ),
    ),
  );
}
