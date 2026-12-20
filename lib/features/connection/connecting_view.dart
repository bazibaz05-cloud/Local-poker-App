import 'package:material_ui/material_ui.dart';

import '../../app/session/session_controller.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';

/// État d'une étape de connexion.
enum StepStatus {
  /// Pas encore commencée.
  pending,

  /// En cours.
  active,

  /// Terminée.
  done,

  /// Échouée.
  failed,
}

/// Étape affichée.
typedef ConnectionStep = ({String label, StepStatus state});

/// Étapes de connexion à afficher (fonction pure, testée).
List<ConnectionStep> connectionSteps({
  required JoinAttempt? attempt,
  required ConnectionStatus? status,
  required ConnectionStage? stage,
  required bool inLobby,
}) {
  final ssid = attempt?.ssid;
  final wifi = attempt?.wifi ?? WifiStep.none;
  final failed = status == ConnectionStatus.failed;
  final opening = stage == ConnectionStage.opening;
  final securing = stage == ConnectionStage.securing;
  final joined = stage == ConnectionStage.joined || inLobby;
  StepStatus table() {
    if (securing || joined) return StepStatus.done;
    if (failed) return StepStatus.failed;
    if (opening || status == ConnectionStatus.connecting) {
      return StepStatus.active;
    }
    return StepStatus.pending;
  }

  StepStatus secure() {
    if (joined) return StepStatus.done;
    if (securing) return failed ? StepStatus.failed : StepStatus.active;
    return StepStatus.pending;
  }

  return [
    if (ssid != null && wifi != WifiStep.none)
      (
        label: Textes.stepWifi(ssid),
        state: switch (wifi) {
          WifiStep.connecting => StepStatus.active,
          WifiStep.done => StepStatus.done,
          WifiStep.failed => StepStatus.failed,
          WifiStep.none => StepStatus.pending,
        },
      ),
    (label: Textes.stepTable, state: table()),
    (label: Textes.stepSecure, state: secure()),
    (
      label: Textes.stepLobby,
      state: inLobby
          ? StepStatus.done
          : joined
          ? StepStatus.active
          : StepStatus.pending,
    ),
  ];
}

/// Écran « Connexion » : étapes successives.
class ConnectingView extends StatelessWidget {
  /// Crée la vue.
  const ConnectingView({
    required this.steps,
    required this.onCancel,
    super.key,
  });

  /// Étapes.
  final List<ConnectionStep> steps;

  /// Abandon.
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              Textes.connectingTitle,
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            for (final step in steps)
              ListTile(
                leading: SizedBox.square(
                  dimension: 28,
                  child: switch (step.state) {
                    StepStatus.active => const Padding(
                      padding: EdgeInsets.all(4),
                      child: CircularProgressIndicator(strokeWidth: 3),
                    ),
                    StepStatus.done => const Icon(
                      Icons.check_circle,
                      color: AppColors.gold,
                    ),
                    StepStatus.failed => Icon(
                      Icons.error,
                      color: theme.colorScheme.error,
                    ),
                    StepStatus.pending => const Icon(
                      Icons.radio_button_unchecked,
                      color: AppColors.textMuted,
                    ),
                  },
                ),
                title: Text(
                  step.label,
                  style: step.state == StepStatus.pending
                      ? const TextStyle(color: AppColors.textMuted)
                      : null,
                ),
              ),
            const SizedBox(height: 24),
            OutlinedButton(onPressed: onCancel, child: const Text(Textes.quit)),
          ],
        ),
      ),
    );
  }
}

/// Action proposée par un écran d'erreur.
typedef ErrorAction = ({String label, IconData icon, VoidCallback onPressed});

/// Écran d'erreur de connexion : cause et actions possibles.
class ConnectionErrorView extends StatelessWidget {
  /// Crée la vue.
  const ConnectionErrorView({
    required this.title,
    required this.message,
    required this.actions,
    super.key,
  });

  /// Titre.
  final String title;

  /// Cause, en clair.
  final String message;

  /// Actions, la première mise en avant.
  final List<ErrorAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.wifi_off, size: 56, color: theme.colorScheme.error),
            const SizedBox(height: 16),
            Text(
              title,
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              style: theme.textTheme.bodyLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            for (final (i, a) in actions.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: i == 0
                    ? FilledButton.icon(
                        onPressed: a.onPressed,
                        icon: Icon(a.icon),
                        label: Text(a.label),
                      )
                    : OutlinedButton.icon(
                        onPressed: a.onPressed,
                        icon: Icon(a.icon),
                        label: Text(a.label),
                      ),
              ),
          ],
        ),
      ),
    );
  }
}
