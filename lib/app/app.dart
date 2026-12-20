import 'package:material_ui/material_ui.dart';

import 'router.dart';
import 'textes.dart';
import 'theme.dart';

/// Racine de l'appli : thème, français, routes.
class PokerLocalApp extends StatelessWidget {
  /// Crée l'appli.
  const PokerLocalApp({super.key, this.initialRoute = Routes.home, this.home});

  /// Première route affichée.
  final String initialRoute;

  /// Page affichée à la place des routes (tests de widgets).
  final Widget? home;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: Textes.appName,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    locale: const Locale('fr', 'FR'),
    supportedLocales: const [Locale('fr', 'FR'), Locale('fr')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: home,
    initialRoute: home == null ? initialRoute : null,
    onGenerateRoute: Routes.onGenerateRoute,
    // La taille de texte du système est respectée, dans des limites qui ne
    // cassent pas la table.
    builder: (context, child) => MediaQuery.withClampedTextScaling(
      minScaleFactor: 0.85,
      maxScaleFactor: 1.3,
      child: child!,
    ),
  );
}
