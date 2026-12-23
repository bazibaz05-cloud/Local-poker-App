import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../features/connection/session_screen.dart';
import '../features/design/design_screen.dart';
import '../features/history/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/lobby/create_table_screen.dart';
import '../features/lobby/host_network_screen.dart';
import '../features/lobby/join_screen.dart';
import '../features/lobby/manual_join_screen.dart';
import '../features/lobby/scan_screen.dart';
import '../features/style/style_screen.dart';
import 'settings/settings_screen.dart';
import 'web/browser_link.dart';
import 'widgets/desktop.dart';

/// Routes nommées (Navigator, sans paquet de routage).
abstract final class Routes {
  /// Accueil.
  static const home = '/';

  /// Création d'une table.
  static const create = '/create';

  /// Choix du réseau de l'hôte (argument : `TableDraft`).
  static const hostNetwork = '/create/network';

  /// Rejoindre une table.
  static const join = '/join';

  /// Scan du QR code (renvoie un `JoinInfo`).
  static const scan = '/join/scan';

  /// Saisie manuelle de l'adresse (argument facultatif : `ManualJoinArgs`).
  static const manual = '/join/manual';

  /// Session en cours : connexion, salon, table, fin de partie.
  static const session = '/session';

  /// Réglages.
  static const settings = '/settings';

  /// Choix du design de la table.
  static const design = '/design';

  /// Historique des mains.
  static const history = '/history';

  /// Personnage, cartes et jetons du joueur.
  static const style = '/style';

  /// Dans un navigateur : la table du lien, sinon l'adresse de la page est
  /// celle de l'hôte et il ne manque que le code.
  static Widget _browserJoin() {
    if (browserJoinInfo case final info?) return LinkJoinScreen(info: info);
    return ManualJoinScreen(
      initial: servedByHost
          ? ManualJoinArgs(ip: Uri.base.host, port: Uri.base.port)
          : null,
    );
  }

  /// Construit la page d'une route.
  static Route<Object?>? onGenerateRoute(RouteSettings settings) {
    final Widget page = switch (settings.name) {
      home => const HomeScreen(),
      create => const DesktopColumn(child: CreateTableScreen()),
      hostNetwork => DesktopColumn(
        child: HostNetworkScreen(draft: settings.arguments! as TableDraft),
      ),
      join when kIsWeb => DesktopColumn(child: _browserJoin()),
      // Un ordinateur ne scanne pas de QR code : saisie directe.
      join when isDesktop => const DesktopColumn(child: ManualJoinScreen()),
      join => const JoinScreen(),
      scan => const ScanScreen(),
      manual => DesktopColumn(
        child: ManualJoinScreen(initial: settings.arguments as ManualJoinArgs?),
      ),
      session => const SessionScreen(),
      Routes.settings => const DesktopColumn(child: SettingsScreen()),
      history => const DesktopColumn(child: HistoryScreen()),
      design => const DesktopColumn(child: DesignScreen()),
      style => const DesktopColumn(child: StyleScreen()),
      _ => const HomeScreen(),
    };
    return MaterialPageRoute<Object?>(settings: settings, builder: (_) => page);
  }
}
