import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/session/client_view.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../app/widgets/dialogs.dart';
import '../../network/network.dart';
import '../lobby/lobby_view.dart';
import '../lobby/manual_join_screen.dart';
import '../table/table_screen.dart';
import 'connecting_view.dart';
import 'session_effects.dart';

/// Ce que l'écran de session doit montrer.
enum SessionPage {
  /// Session terminée (ou jamais commencée).
  ended,

  /// Connexion en cours (Wi-Fi, table, salon).
  connecting,

  /// Le Wi-Fi de la table n'a pas pu être rejoint.
  wifiFailed,

  /// Connexion impossible ou perdue définitivement.
  failed,

  /// Salon.
  lobby,

  /// Table (partie en cours ou terminée).
  table,
}

/// Choisit la page à montrer (fonction pure, testée).
SessionPage sessionPage(
  SessionState session,
  ClientView? view,
  HostView? host,
) {
  if (session.role == SessionRole.none) return SessionPage.ended;
  if (session.client == null && session.host == null) {
    return session.joining?.wifi == WifiStep.failed
        ? SessionPage.wifiFailed
        : SessionPage.connecting;
  }
  if (session.client == null) {
    // Hôte qui ne joue pas.
    return host == null || host.phase == TablePhase.lobby
        ? SessionPage.lobby
        : SessionPage.table;
  }
  if (view == null) return SessionPage.connecting;
  if (view.status == ConnectionStatus.failed) return SessionPage.failed;
  if (view.inGame) return SessionPage.table;
  if (view.lobby != null) return SessionPage.lobby;
  return SessionPage.connecting;
}

/// Session en cours : connexion, salon, table, erreurs.
class SessionScreen extends ConsumerWidget {
  /// Crée l'écran.
  const SessionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final view = ref.watch(clientViewProvider);
    final host = ref.watch(hostViewProvider);
    final page = sessionPage(session, view, host);
    final controller = ref.read(sessionProvider.notifier);

    Future<void> quit({bool confirm = true}) async {
      if (confirm && page != SessionPage.ended) {
        final ok = await confirmDialog(
          context,
          message: session.isHost
              ? Textes.closeTableConfirm
              : Textes.leaveTableConfirm,
          confirmLabel: session.isHost ? Textes.closeTable : Textes.leaveTable,
          destructive: true,
        );
        if (!ok) return;
      }
      await controller.end();
      if (context.mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }

    final Widget body = switch (page) {
      SessionPage.ended => ConnectionErrorView(
        title: Textes.connectionFailed,
        message: 'La session est terminée.',
        actions: [
          (
            label: Textes.backHome,
            icon: Icons.home,
            onPressed: () => unawaited(quit(confirm: false)),
          ),
        ],
      ),
      SessionPage.connecting => ConnectingView(
        steps: connectionSteps(
          attempt: session.joining,
          status: view?.status,
          stage: view?.stage,
          inLobby: view?.lobby != null,
        ),
        onCancel: () => unawaited(quit(confirm: false)),
      ),
      SessionPage.wifiFailed => _wifiFailed(context, session, controller, quit),
      SessionPage.failed => _failed(context, session, view!, controller, quit),
      SessionPage.lobby => Column(
        children: [
          NetworkAlertBanner(
            alert: session.alert,
            onReconnectWifi: () => unawaited(
              reconnectWifiWithFeedback(context, controller.reconnectWifi),
            ),
          ),
          Expanded(child: _lobby(context, ref, session, view, host)),
        ],
      ),
      SessionPage.table => TableScreen(onQuit: () => unawaited(quit())),
    };

    final title = switch (page) {
      SessionPage.lobby => Textes.lobbyTitle,
      SessionPage.connecting ||
      SessionPage.wifiFailed ||
      SessionPage.failed => Textes.connectingTitle,
      _ => null,
    };

    final screen = PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(quit());
      },
      child: page == SessionPage.table
          ? body
          : Scaffold(
              appBar: title == null
                  ? null
                  : AppBar(
                      title: Text(title),
                      automaticallyImplyLeading: false,
                      actions: [
                        if (page == SessionPage.lobby)
                          TextButton(
                            onPressed: () => unawaited(quit()),
                            child: Text(
                              session.isHost
                                  ? Textes.closeTable
                                  : Textes.leaveTable,
                            ),
                          ),
                      ],
                    ),
              body: SafeArea(child: body),
            ),
    );
    return SessionEffects(
      keepAwake: page == SessionPage.lobby || page == SessionPage.table,
      child: screen,
    );
  }

  Widget _lobby(
    BuildContext context,
    WidgetRef ref,
    SessionState session,
    ClientView? view,
    HostView? host,
  ) {
    final controller = ref.read(sessionProvider.notifier);
    if (host != null) {
      final settings = ref.watch(settingsProvider);
      return HostLobbyView(
        session: host.session,
        lobby: host.lobby,
        myId: view?.playerId,
        onStart: controller.startGame,
        onAddBot: settings.developerMode
            ? () => unawaited(
                controller.addBot(fast: settings.fastBots).catchError((
                  Object e,
                ) {
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(e is ClientFailure ? e.message : '$e'),
                    ),
                  );
                }),
              )
            : null,
        onKick: (player) async {
          final ok = await confirmDialog(
            context,
            message: '${Textes.kick} ${player.pseudo} ?',
            confirmLabel: Textes.kick,
            destructive: true,
          );
          if (ok) controller.kick(player.id);
        },
      );
    }
    return PlayerLobbyView(lobby: view!.lobby!, myId: view.playerId);
  }

  Widget _wifiFailed(
    BuildContext context,
    SessionState session,
    SessionController controller,
    Future<void> Function({bool confirm}) quit,
  ) {
    final attempt = session.joining!;
    return ConnectionErrorView(
      title: Textes.stepWifi(attempt.ssid ?? ''),
      message:
          '${attempt.wifiError ?? ''}\n\nVous pouvez aussi rejoindre ce '
          'Wi-Fi depuis les réglages du téléphone, puis revenir ici.',
      actions: [
        (
          label: Textes.retry,
          icon: Icons.refresh,
          onPressed: () => unawaited(_ignore(controller.retryJoin())),
        ),
        (
          label: 'J’ai rejoint le Wi-Fi',
          icon: Icons.wifi,
          onPressed: () => unawaited(_ignore(controller.continueWithoutWifi())),
        ),
        (
          label: Textes.quit,
          icon: Icons.close,
          onPressed: () => unawaited(quit(confirm: false)),
        ),
      ],
    );
  }

  Widget _failed(
    BuildContext context,
    SessionState session,
    ClientView view,
    SessionController controller,
    Future<void> Function({bool confirm}) quit,
  ) {
    final failure = view.failure;
    final final_ = failure?.code?.endsSession ?? false;
    final attempt = session.joining;
    final client = session.client;
    final wasSeated = client?.session != null;
    return ConnectionErrorView(
      title: wasSeated ? Textes.connectionLost : Textes.connectionFailed,
      message: failure?.message ?? 'Connexion impossible.',
      actions: [
        if (!final_) ...[
          (
            label: Textes.retry,
            icon: Icons.refresh,
            onPressed: () {
              if (wasSeated) {
                controller.retryNow();
              } else {
                unawaited(_ignore(controller.retryJoin()));
              }
            },
          ),
          if (attempt?.ssid != null)
            (
              label: Textes.reconnectWifi,
              icon: Icons.wifi,
              onPressed: () => unawaited(
                reconnectWifiWithFeedback(context, controller.reconnectWifi),
              ),
            ),
          if (!wasSeated && attempt != null)
            (
              label: Textes.enterAddress,
              icon: Icons.keyboard,
              onPressed: () => unawaited(
                Navigator.of(context).pushNamed(
                  Routes.manual,
                  arguments: ManualJoinArgs(
                    ip: attempt.target.host,
                    port: attempt.target.port,
                  ),
                ),
              ),
            ),
        ],
        (
          label: final_ ? Textes.backHome : Textes.quit,
          icon: final_ ? Icons.home : Icons.close,
          onPressed: () => unawaited(quit(confirm: false)),
        ),
      ],
    );
  }

  static Future<void> _ignore(Future<void> future) =>
      future.catchError((Object _) {
        // L'échec est affiché par l'écran.
      });
}
