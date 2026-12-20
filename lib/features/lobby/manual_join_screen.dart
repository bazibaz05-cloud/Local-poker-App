import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../network/network.dart';
import 'create_table_screen.dart';
import 'join_screen.dart';

/// Valeurs préremplies de la saisie manuelle.
final class ManualJoinArgs {
  /// Crée les valeurs.
  const ManualJoinArgs({this.ip, this.port});

  /// Adresse IP de l'hôte.
  final String? ip;

  /// Port de l'hôte.
  final int? port;
}

/// Résultat de la vérification des champs de la saisie manuelle.
typedef ManualJoinCheck = ({HostTarget? target, String? error});

/// Vérifie les champs saisis (fonction pure, testée).
ManualJoinCheck checkManualJoin({
  required String ip,
  required String port,
  required String code,
}) {
  final address = InternetAddress.tryParse(ip.trim());
  if (address == null || address.type != InternetAddressType.IPv4) {
    return (target: null, error: Textes.invalidIp);
  }
  final p = int.tryParse(port.trim());
  if (p == null || p < 1 || p > 65535) {
    return (target: null, error: Textes.invalidPort);
  }
  final normalized = normalizeVerificationCode(code);
  if (normalized.length != 8) return (target: null, error: Textes.invalidCode);
  return (
    target: HostTarget(
      host: address.address,
      port: p,
      verificationCode: normalized,
    ),
    error: null,
  );
}

/// Saisie de l'adresse de l'hôte et du code de vérification.
class ManualJoinScreen extends ConsumerStatefulWidget {
  /// Crée l'écran.
  const ManualJoinScreen({this.initial, super.key});

  /// Valeurs préremplies.
  final ManualJoinArgs? initial;

  @override
  ConsumerState<ManualJoinScreen> createState() => _ManualJoinScreenState();
}

class _ManualJoinScreenState extends ConsumerState<ManualJoinScreen> {
  late final TextEditingController _pseudo;
  late final TextEditingController _ip;
  late final TextEditingController _port;
  final _code = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _pseudo = TextEditingController(
      text: ref.read(settingsProvider).lastPseudo,
    );
    _ip = TextEditingController(text: widget.initial?.ip ?? '');
    _port = TextEditingController(
      text: '${widget.initial?.port ?? defaultPort}',
    );
  }

  @override
  void dispose() {
    _pseudo.dispose();
    _ip.dispose();
    _port.dispose();
    _code.dispose();
    super.dispose();
  }

  void _join() {
    final pseudo = _pseudo.text.trim();
    if (!isValidPseudo(pseudo)) {
      setState(() => _error = Textes.invalidPseudo);
      return;
    }
    final check = checkManualJoin(
      ip: _ip.text,
      port: _port.text,
      code: _code.text,
    );
    final target = check.target;
    if (target == null) {
      setState(() => _error = check.error);
      return;
    }
    ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(lastPseudo: pseudo));
    unawaited(
      ref.read(sessionProvider.notifier).join(target, pseudo).catchError((
        Object _,
      ) {
        // L'échec est affiché par l'écran de session.
      }),
    );
    unawaited(
      Navigator.of(context)
          .pushNamedAndRemoveUntil(Routes.session, (route) => route.isFirst),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.manualTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            PseudoField(controller: _pseudo),
            const SizedBox(height: 8),
            TextField(
              controller: _ip,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9.]')),
              ],
              decoration: const InputDecoration(
                labelText: Textes.ipAddress,
                hintText: Textes.ipHint,
                prefixIcon: Icon(Icons.lan),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _port,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: Textes.port),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: [LengthLimitingTextInputFormatter(9)],
              decoration: const InputDecoration(
                labelText: Textes.verificationCode,
                hintText: Textes.verificationHint,
                helperText: 'Affiché dans le salon, sous le QR code.',
                prefixIcon: Icon(Icons.verified_user),
              ),
              onSubmitted: (_) => _join(),
            ),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _join,
              icon: const Icon(Icons.login),
              label: const Text(Textes.join),
            ),
          ],
        ),
      ),
    );
  }
}
