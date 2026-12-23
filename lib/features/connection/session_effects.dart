import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/history/hand_history.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../network/network.dart';
import '../../platform/device_channel.dart';
import '../../platform/platform_providers.dart';

/// Rejoint à nouveau le Wi-Fi de la table et affiche l'erreur éventuelle.
Future<void> reconnectWifiWithFeedback(
  BuildContext context,
  Future<String?> Function() reconnect,
) async {
  final error = await reconnect();
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}

/// Effets de la session sur le téléphone : écran gardé allumé pendant le
/// salon et la partie, connexion vérifiée au retour au premier plan,
/// vibration à mon tour, historique des mains tenu à jour.
class SessionEffects extends ConsumerStatefulWidget {
  /// Crée les effets.
  const SessionEffects({
    required this.keepAwake,
    required this.child,
    super.key,
  });

  /// Garde l'écran allumé.
  final bool keepAwake;

  /// Contenu.
  final Widget child;

  @override
  ConsumerState<SessionEffects> createState() => _SessionEffectsState();
}

class _SessionEffectsState extends ConsumerState<SessionEffects> {
  late final DeviceChannel _device = ref.read(deviceChannelProvider);
  late final AppLifecycleListener _lifecycle;
  bool? _awake;
  StreamSubscription<ClientEvent>? _turns;
  int? _requestId;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(sessionProvider.notifier).onAppResumed(),
    );
    ref
      ..listenManual(handHistoryProvider, (_, _) {})
      ..listenManual(sessionProvider.select((s) => s.client), (_, client) {
        unawaited(_turns?.cancel());
        _turns = client?.events.listen(_onEvent);
        _requestId = client?.model.request?.requestId;
      }, fireImmediately: true);
    _sync();
  }

  /// Vibre à chaque nouvelle demande, quel que soit l'écran affiché. Une
  /// demande répétée (banque de temps, reconnexion) ne vibre pas.
  void _onEvent(ClientEvent event) {
    if (event
        case MessageReceived(
          change: ModelChange(payload: ActionRequestPayload(:final requestId)),
        )
        when requestId != _requestId) {
      _requestId = requestId;
      if (ref.read(settingsProvider).vibrationsOn) {
        unawaited(_device.vibrate());
      }
    }
  }

  @override
  void didUpdateWidget(SessionEffects old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_awake == widget.keepAwake) return;
    _awake = widget.keepAwake;
    unawaited(_device.keepScreenOn(widget.keepAwake));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    unawaited(_turns?.cancel());
    if (_awake ?? false) unawaited(_device.keepScreenOn(false));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Bandeau d'alerte réseau (point d'accès arrêté, Wi-Fi perdu), ou rien.
class NetworkAlertBanner extends StatelessWidget {
  /// Crée le bandeau.
  const NetworkAlertBanner({
    required this.alert,
    this.onReconnectWifi,
    super.key,
  });

  /// Alerte en cours.
  final NetworkAlert alert;

  /// « Se reconnecter au Wi-Fi » (joueur).
  final VoidCallback? onReconnectWifi;

  @override
  Widget build(BuildContext context) {
    final (text, action) = switch (alert) {
      NetworkAlert.none => (null, null),
      NetworkAlert.hotspotStopped => (Textes.hotspotStopped, null),
      NetworkAlert.wifiLost => (Textes.wifiLost, onReconnectWifi),
    };
    if (text == null) return const SizedBox.shrink();
    return Semantics(
      liveRegion: true,
      child: Material(
        color: AppColors.danger.withValues(alpha: 0.9),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.wifi_off, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      text,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: Colors.white),
                    ),
                    if (action != null)
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: action,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          child: const Text(Textes.reconnectWifi),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
