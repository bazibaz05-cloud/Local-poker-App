import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/session/host_session.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../network/network.dart';
import '../../platform/local_address.dart';
import '../../platform/platform_error.dart';
import '../../platform/platform_providers.dart';
import 'create_table_screen.dart';

/// Façon d'accueillir les joueurs.
enum HostNetworkMode {
  /// Point d'accès créé par l'appli (Android).
  hotspot,

  /// Partage de connexion de l'iPhone, activé à la main.
  iosHotspot,

  /// Wi-Fi commun déjà en place.
  sameWifi,
}

/// Choix du réseau de la table, puis ouverture de la table.
class HostNetworkScreen extends ConsumerStatefulWidget {
  /// Crée l'écran.
  const HostNetworkScreen({required this.draft, super.key});

  /// Table à ouvrir.
  final TableDraft draft;

  @override
  ConsumerState<HostNetworkScreen> createState() => _HostNetworkScreenState();
}

class _HostNetworkScreenState extends ConsumerState<HostNetworkScreen> {
  late HostNetworkMode _mode;
  final _ssid = TextEditingController();
  final _password = TextEditingController();
  List<LocalAddress>? _addresses;
  String? _address;
  bool _busy = false;
  String? _busyText;
  String? _error;

  List<HostNetworkMode> get _modes => [
    if (ref.read(hotspotChannelProvider).isSupported) HostNetworkMode.hotspot,
    if (Platform.isIOS) HostNetworkMode.iosHotspot,
    HostNetworkMode.sameWifi,
  ];

  @override
  void initState() {
    super.initState();
    _mode = _modes.first;
    final settings = ref.read(settingsProvider);
    _ssid.text = settings.lastSsid;
    _password.text = settings.lastPassword;
    unawaited(_loadAddresses());
  }

  @override
  void dispose() {
    _ssid.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _loadAddresses() async {
    final list = await listLocalAddresses();
    if (!mounted) return;
    setState(() {
      _addresses = list;
      if (!list.any((a) => a.address == _address)) {
        _address = list.isEmpty ? null : list.first.address;
      }
    });
  }

  bool get _needsAddress => _mode != HostNetworkMode.hotspot;

  Future<void> _open() async {
    setState(() {
      _busy = true;
      _error = null;
      _busyText = _mode == HostNetworkMode.hotspot
          ? Textes.startingHotspot
          : null;
    });
    final controller = ref.read(sessionProvider.notifier);
    final hotspot = ref.read(hotspotChannelProvider);
    var startedHotspot = false;
    try {
      final HostNetwork network;
      switch (_mode) {
        case HostNetworkMode.hotspot:
          final info = await hotspot.start();
          startedHotspot = true;
          network = HostNetwork(
            ip: info.ip,
            ssid: info.ssid,
            password: info.password,
            security: info.security,
            hotspot: true,
          );
        case HostNetworkMode.iosHotspot:
          final ssid = _ssid.text.trim();
          final password = _password.text;
          ref
              .read(settingsProvider.notifier)
              .update(
                (s) => s.copyWith(lastSsid: ssid, lastPassword: password),
              );
          network = HostNetwork(
            ip: _address!,
            ssid: ssid.isEmpty ? null : ssid,
            password: ssid.isEmpty || password.isEmpty ? null : password,
            security: ssid.isEmpty ? null : WifiSecurity.wpa2,
          );
        case HostNetworkMode.sameWifi:
          network = HostNetwork(ip: _address!);
      }
      await controller.createTable(
        config: widget.draft.config,
        network: network,
        playing: widget.draft.playing,
        pseudo: widget.draft.pseudo,
      );
      if (!mounted) return;
      await Navigator.of(context)
          .pushNamedAndRemoveUntil(Routes.session, (route) => route.isFirst);
    } on PlatformFailure catch (e) {
      _fail(e.messageFr);
    } on ClientFailure catch (e) {
      _fail(e.message);
    } on SocketException catch (e) {
      if (startedHotspot) await hotspot.stop();
      _fail('Impossible d’ouvrir la table : ${e.message}');
    } on Object catch (e) {
      if (startedHotspot) await hotspot.stop();
      _fail('Impossible d’ouvrir la table : $e');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final addresses = _addresses;
    final canOpen = !_busy && (!_needsAddress || _address != null);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.networkTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            RadioGroup<HostNetworkMode>(
              groupValue: _mode,
              onChanged: (m) {
                if (_busy || m == null) return;
                setState(() => _mode = m);
              },
              child: Column(
                children: [
                  for (final mode in _modes)
                    RadioListTile<HostNetworkMode>(
                      value: mode,
                      title: Text(switch (mode) {
                        HostNetworkMode.hotspot => Textes.hotspotOption,
                        HostNetworkMode.iosHotspot => Textes.iosHotspotOption,
                        HostNetworkMode.sameWifi => Textes.sameWifiOption,
                      }),
                      subtitle: Text(switch (mode) {
                        HostNetworkMode.hotspot => Textes.hotspotHint,
                        HostNetworkMode.iosHotspot =>
                          'Les joueurs rejoignent le partage de connexion de '
                              'cet iPhone.',
                        HostNetworkMode.sameWifi => Textes.sameWifiHint,
                      }),
                    ),
                ],
              ),
            ),
            if (_mode == HostNetworkMode.iosHotspot) ...[
              const SizedBox(height: 8),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(Textes.iosHotspotGuide),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _ssid,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: Textes.wifiName,
                  hintText: 'iPhone de …',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _password,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: Textes.wifiPassword,
                  helperText:
                      'Enregistré sur ce téléphone pour la prochaine fois.',
                ),
              ),
            ],
            if (_needsAddress) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      Textes.chooseAddress,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: Textes.refresh,
                    onPressed: _busy ? null : _loadAddresses,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              if (addresses == null)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (addresses.isEmpty)
                Text(Textes.noAddress, style: theme.textTheme.bodyMedium)
              else
                RadioGroup<String>(
                  groupValue: _address,
                  onChanged: (a) {
                    if (!_busy) setState(() => _address = a);
                  },
                  child: Column(
                    children: [
                      for (final a in addresses)
                        RadioListTile<String>(
                          value: a.address,
                          title: Text(a.address),
                          subtitle: Text(a.interfaceName),
                        ),
                    ],
                  ),
                ),
            ],
            if (defaultTargetPlatform == TargetPlatform.windows) ...[
              const SizedBox(height: 16),
              Text(Textes.windowsHostHint, style: theme.textTheme.bodyMedium),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 16),
              Text(
                error,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: canOpen ? _open : null,
              icon: _busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_tethering),
              label: Text(_busyText ?? Textes.openTable),
            ),
          ],
        ),
      ),
    );
  }
}
