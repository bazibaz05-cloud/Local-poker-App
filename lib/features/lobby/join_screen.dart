import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/textes.dart';
import '../../network/network.dart';
import 'create_table_screen.dart';

/// Champ « Pseudo » prérempli avec le dernier pseudo utilisé.
class PseudoField extends StatelessWidget {
  /// Crée le champ.
  const PseudoField({required this.controller, this.enabled = true, super.key});

  /// Texte du champ.
  final TextEditingController controller;

  /// Champ modifiable.
  final bool enabled;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    maxLength: maxPseudoLength,
    textCapitalization: TextCapitalization.words,
    inputFormatters: [LengthLimitingTextInputFormatter(maxPseudoLength)],
    decoration: const InputDecoration(
      labelText: Textes.pseudo,
      helperText: Textes.pseudoHint,
      prefixIcon: Icon(Icons.person),
    ),
  );
}

/// Lance l'entrée à une table depuis un QR code et ouvre l'écran de session.
void startJoinFromQr(BuildContext context, WidgetRef ref, JoinInfo info) {
  final pseudo = ref.read(settingsProvider).lastPseudo;
  unawaited(
    ref.read(sessionProvider.notifier).joinWithInfo(info, pseudo).catchError((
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

/// Rejoindre la table du lien ouvert dans le navigateur : il ne manque que le
/// pseudo.
class LinkJoinScreen extends ConsumerStatefulWidget {
  /// Crée l'écran.
  const LinkJoinScreen({required this.info, super.key});

  /// Table du lien.
  final JoinInfo info;

  @override
  ConsumerState<LinkJoinScreen> createState() => _LinkJoinScreenState();
}

class _LinkJoinScreenState extends ConsumerState<LinkJoinScreen> {
  late final _pseudo = TextEditingController(
    text: ref.read(settingsProvider).lastPseudo,
  );
  String? _error;

  @override
  void dispose() {
    _pseudo.dispose();
    super.dispose();
  }

  void _join() {
    final pseudo = _pseudo.text.trim();
    if (!isValidPseudo(pseudo)) {
      setState(() => _error = Textes.invalidPseudo);
      return;
    }
    ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(lastPseudo: pseudo));
    startJoinFromQr(context, ref, widget.info);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.joinTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              Textes.linkTable(widget.info.tableId),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            PseudoField(controller: _pseudo),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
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

/// Rejoindre une table : pseudo, puis QR code ou saisie manuelle.
class JoinScreen extends ConsumerStatefulWidget {
  /// Crée l'écran.
  const JoinScreen({super.key});

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  late final TextEditingController _pseudo;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pseudo = TextEditingController(
      text: ref.read(settingsProvider).lastPseudo,
    );
  }

  @override
  void dispose() {
    _pseudo.dispose();
    super.dispose();
  }

  bool _savePseudo() {
    final pseudo = _pseudo.text.trim();
    if (!isValidPseudo(pseudo)) {
      setState(() => _error = Textes.invalidPseudo);
      return false;
    }
    setState(() => _error = null);
    ref
        .read(settingsProvider.notifier)
        .update((s) => s.copyWith(lastPseudo: pseudo));
    return true;
  }

  Future<void> _scan() async {
    if (!_savePseudo()) return;
    final info = await Navigator.of(context).pushNamed<Object?>(Routes.scan);
    if (!mounted || info is! JoinInfo) return;
    startJoinFromQr(context, ref, info);
  }

  Future<void> _manual() async {
    if (!_savePseudo()) return;
    await Navigator.of(context).pushNamed<Object?>(Routes.manual);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text(Textes.joinTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            PseudoField(controller: _pseudo),
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _scan,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text(Textes.scanQr),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _manual,
              icon: const Icon(Icons.keyboard),
              label: const Text(Textes.manualEntry),
            ),
            const SizedBox(height: 24),
            Text(
              'Le QR code est affiché dans le salon, sur le téléphone de '
              'l’hôte. Sans caméra, demandez-lui l’adresse et le code de '
              'vérification.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
