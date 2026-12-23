import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' hide Card;
import 'package:poker_engine/poker_engine.dart';

import '../../app/format.dart';
import '../../app/router.dart';
import '../../app/session/client_view.dart';
import '../../app/session/session_controller.dart';
import '../../app/settings/local_store.dart';
import '../../app/settings/settings_controller.dart';
import '../../app/settings/table_design.dart';
import '../../app/sound/saloon_audio.dart';
import '../../app/sound/sound_kind.dart';
import '../../app/sound/sound_service.dart';
import '../../app/textes.dart';
import '../../app/theme.dart';
import '../../app/widgets/desktop.dart';
import '../../network/network.dart';
import '../connection/session_effects.dart';
import 'action_bar.dart';
import 'designs/design_view.dart';
import 'designs/realistic/realistic_design.dart';
import 'effects/table_animator.dart';
import 'effects/table_plan.dart';
import 'effects/table_sounds.dart';
import 'game_over_view.dart';
import 'my_hand.dart';
import 'players_dialog.dart';
import 'table_news.dart';
import 'table_ui.dart';

/// Construit les données de la table depuis la session (fonction pure,
/// testée) : vue du joueur s'il joue, sinon vue publique de l'hôte.
///
/// [myStyle] : mon apparence, montrée sans attendre l'hôte, qui peut aussi
/// être trop ancien pour la connaître.
TableUi? tableUiOf(
  SessionState session,
  ClientView? view,
  HostView? host, {
  PlayerStyle? myStyle,
}) {
  final client = session.client;
  if (client != null && view != null && view.inGame) {
    return TableUi(
      table: view.table!,
      config: view.game!.config,
      remainingMs: client.remainingMs,
      myId: view.playerId,
      mySeat: view.mySeat,
      myCards: view.myCards,
      request: view.request,
      showdown: view.showdown,
      handResult: view.handResult,
      gameOver: view.gameOver,
      isHost: session.isHost,
      connection: view.status,
      looking: view.looking,
      gestures: view.gestures,
      styles: {...view.styles, ?view.playerId: ?myStyle},
      signals: view.signals,
      rebuys: view.rebuys,
      rebuyAsks: host?.rebuyAsks ?? const [],
    );
  }
  final table = host?.table;
  if (client == null && host != null && table != null) {
    return TableUi(
      table: table,
      config: host.session.host.config,
      remainingMs: host.session.remainingMs,
      gameOver: host.gameOver,
      isHost: true,
      looking: host.looking,
      gestures: host.gestures,
      rebuyAsks: host.rebuyAsks,
      styles: host.styles,
    );
  }
  return null;
}

/// Clé des statistiques du design réaliste.
const _statsKey = 'saloon_stats';

/// Écran de la table.
class TableScreen extends ConsumerWidget {
  /// Crée l'écran.
  const TableScreen({required this.onQuit, super.key});

  /// Quitter la table (ou la fermer, pour l'hôte), après confirmation.
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final view = ref.watch(clientViewProvider);
    final host = ref.watch(hostViewProvider);
    final haptics = ref.watch(settingsProvider.select((s) => s.vibrationsOn));
    final reduced = ref.watch(settingsProvider.select((s) => s.reducedMotion));
    final beginner = ref.watch(beginnerDesignsProvider);
    final design = ref
        .watch(settingsProvider.select((s) => s.design))
        .allowed(beginnerDesigns: beginner);
    final choices = ref.watch(settingsProvider.select((s) => s.designChoices));
    final style = ref.watch(settingsProvider.select((s) => s.style));
    final ui = tableUiOf(session, view, host, myStyle: style);
    final controller = ref.read(sessionProvider.notifier);
    if (ui == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    void onSound(SoundCue cue) {
      final volume = cueVolume(
        cue,
        settings: ref.read(settingsProvider),
        ringer: ref.read(ringerModeProvider),
        mySeat: ui.mySeat,
        isHost: ui.isHost,
        demo: session.role == SessionRole.demo,
      );
      if (volume != null) {
        ref.read(soundServiceProvider).play(cue.sfx, volume: volume);
      }
    }

    final store = ref.read(localStoreProvider);
    final body = DesktopTableZoom(
      design: design,
      child: TableBody(
        ui: ui,
        design: design,
        choices: choices,
        haptics: haptics,
        reducedMotion: reduced,
        onSound: onSound,
        saloon: SaloonServices(
          audio: design == TableDesign.realiste
              ? ref.watch(saloonAudioProvider)
              : null,
          loadStats: () => readJsonObject(store, _statsKey),
          saveStats: (json) =>
              unawaited(store.write(_statsKey, jsonEncode(json))),
          radioMuted: ref.watch(
            settingsProvider.select(
              (s) => s.mutedSounds.contains(SoundKind.radio),
            ),
          ),
        ),
        alert: session.alert,
        commands: TableCommands(
          act: controller.act,
          pause: controller.pause,
          resume: controller.resume,
          sitBack: controller.sitBack,
          retry: controller.retryNow,
          newGame: controller.startGame,
          settings: () =>
              unawaited(Navigator.of(context).pushNamed(Routes.settings)),
          quit: onQuit,
          reconnectWifi: controller.reconnectWifi,
          look: controller.look,
          gesture: controller.gesture,
          showHand: controller.showHand,
          chooseDesign: () =>
              unawaited(Navigator.of(context).pushNamed(Routes.design)),
          history: () =>
              unawaited(Navigator.of(context).pushNamed(Routes.history)),
          players: session.isHost
              ? () => unawaited(showPlayersDialog(context))
              : null,
          askRebuy: controller.askRebuy,
          answerRebuy: controller.answerRebuy,
        ),
      ),
    );
    return TableOrientation(design: design, child: body);
  }
}

/// Commandes de la table.
final class TableCommands {
  /// Crée les commandes.
  const TableCommands({
    required this.act,
    required this.pause,
    required this.resume,
    required this.sitBack,
    required this.retry,
    required this.newGame,
    required this.settings,
    required this.quit,
    this.reconnectWifi,
    this.look = _ignoreLook,
    this.gesture = _ignoreGesture,
    this.showHand = _ignoreShow,
    this.chooseDesign,
    this.history,
    this.players,
    this.askRebuy = _ignoreAsk,
    this.answerRebuy = _ignoreAnswer,
  });

  static bool _ignoreAsk() => false;

  static void _ignoreAnswer(String playerId, {required bool accept}) {}

  static void _ignoreLook({required bool looking}) {}

  static bool _ignoreGesture(TableGesture gesture) => false;

  static bool _ignoreShow(int handNumber) => false;

  /// Aucune commande (captures, tests).
  static final none = TableCommands(
    act: (_) => false,
    pause: () => false,
    resume: () => false,
    sitBack: () => false,
    retry: () {},
    newGame: () {},
    settings: () {},
    quit: () {},
  );

  /// Envoie une action.
  final bool Function(PlayerAction action) act;

  /// Met en pause (hôte).
  final bool Function() pause;

  /// Reprend (hôte).
  final bool Function() resume;

  /// « Je suis de retour ».
  final bool Function() sitBack;

  /// Reconnexion immédiate.
  final void Function() retry;

  /// Nouvelle partie (hôte).
  final void Function() newGame;

  /// Ouvre les réglages.
  final void Function() settings;

  /// Quitte ou ferme la table.
  final void Function() quit;

  /// Rejoint à nouveau le Wi-Fi de la table ; renvoie l'erreur éventuelle.
  final Future<String?> Function()? reconnectWifi;

  /// Je regarde mes cartes, ou j'arrête (les autres voient un œil).
  final void Function({required bool looking}) look;

  /// Fait un geste, vu par toute la table.
  final bool Function(TableGesture gesture) gesture;

  /// Montre mes cartes de la main terminée.
  final bool Function(int handNumber) showHand;

  /// Ouvre le choix du design de la table.
  final void Function()? chooseDesign;

  /// Ouvre l'historique des mains.
  final void Function()? history;

  /// Ouvre la liste des joueurs, pour en exclure un (hôte).
  final void Function()? players;

  /// Éliminé, je demande une nouvelle chance.
  final bool Function() askRebuy;

  /// Accepte ou refuse la nouvelle chance d'un joueur (hôte).
  final void Function(String playerId, {required bool accept}) answerRebuy;
}

/// Table complète : barre du haut, table, mes cartes, barre d'action,
/// voiles (pause, fin de partie). Sans provider : testable seule.
class TableBody extends StatelessWidget {
  /// Crée la table.
  const TableBody({
    required this.ui,
    required this.commands,
    this.haptics = true,
    this.reducedMotion = false,
    this.onSound,
    this.saloon = const SaloonServices(),
    this.alert = NetworkAlert.none,
    this.design = TableDesign.classique,
    this.choices = const DesignChoices(),
    super.key,
  });

  /// Design de la table sur ce téléphone.
  final TableDesign design;

  /// Réglages des designs.
  final DesignChoices choices;

  /// Alerte réseau (point d'accès arrêté, Wi-Fi perdu).
  final NetworkAlert alert;

  /// Animations réduites (réglage) ; le réglage du système s'y ajoute.
  final bool reducedMotion;

  /// Son de la table à jouer (filtré selon D8 par l'appelant).
  final void Function(SoundCue cue)? onSound;

  /// Sons et statistiques du design réaliste.
  final SaloonServices saloon;

  /// Données affichées.
  final TableUi ui;

  /// Commandes.
  final TableCommands commands;

  /// Vibrations activées.
  final bool haptics;

  @override
  Widget build(BuildContext context) {
    final t = ui.table;
    final me = ui.me;
    final c = commands;
    final request = ui.connection == ConnectionStatus.connected
        ? ui.currentRequest
        : null;
    final over = t.isOver && ui.gameOver != null;
    // La table a une mise en page fixe : texte agrandi jusqu'à 130 %.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: _scaffold(context, t, me, c, request, over),
    );
  }

  Widget _scaffold(
    BuildContext context,
    TableStatePayload t,
    SeatState? me,
    TableCommands c,
    ActionRequestPayload? request,
    bool over,
  ) {
    final background = designBackground(design, choices);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: background.computeLuminance() > 0.4
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: background,
        body: SafeArea(
          child: Column(
            children: [
              for (final ask in ui.rebuyAsks)
                RebuyBanner(
                  key: ValueKey('rebuy-${ask.id}'),
                  ask: ask,
                  amount: ui.config.startingStack,
                  onAnswer: ({required accept}) =>
                      c.answerRebuy(ask.id, accept: accept),
                ),
              TableNews(table: t, mySeat: ui.mySeat),
              Expanded(child: _stack(context, t, me, c, request, over)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stack(
    BuildContext context,
    TableStatePayload t,
    SeatState? me,
    TableCommands c,
    ActionRequestPayload? request,
    bool over,
  ) {
    final classic = design == TableDesign.classique;
    final reduced = reducedMotion || MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        Column(
          children: [
            if (classic)
              _TopBar(
                ui: ui,
                onPause: ui.isHost && !t.isOver
                    ? () => t.paused ? c.resume() : c.pause()
                    : null,
                onSettings: c.settings,
                onDesign: c.chooseDesign,
                onHistory: c.history,
                onPlayers: c.players,
                onQuit: c.quit,
              ),
            NetworkAlertBanner(
              alert: alert,
              onReconnectWifi: switch (c.reconnectWifi) {
                final reconnect? => () => unawaited(
                  reconnectWifiWithFeedback(context, reconnect),
                ),
                null => null,
              },
            ),
            if (ui.connection == ConnectionStatus.reconnecting &&
                alert != NetworkAlert.wifiLost)
              _Banner(
                icon: Icons.wifi_off,
                text: Textes.connectionLost,
                action: Textes.retry,
                onAction: c.retry,
              ),
            if (classic)
              ..._classic(t, me, c, request, reduced)
            else
              Expanded(
                child: DesignView(
                  design: design,
                  ui: ui,
                  commands: c,
                  choices: choices,
                  haptics: haptics && !ui.spectator,
                  reducedMotion: reduced,
                  onSound: onSound,
                  saloon: saloon,
                ),
              ),
          ],
        ),
        if (t.paused && !over)
          _PauseVeil(isHost: ui.isHost, onResume: ui.isHost ? c.resume : null),
        if (over)
          Positioned.fill(
            child: _LateReveal(
              // Le temps de voir la créature emporter le dernier perdant.
              delay: design == TableDesign.realiste && !reduced
                  ? const Duration(seconds: 9)
                  : Duration.zero,
              child: GameOverView(
                result: ui.gameOver!,
                myId: ui.myId,
                isHost: ui.isHost,
                onNewGame: ui.isHost ? c.newGame : null,
                onAskRebuy: ui.canAskRebuy ? c.askRebuy : null,
                rebuyAsked: ui.rebuyAsked,
                onQuit: c.quit,
              ),
            ),
          ),
      ],
    );
  }

  /// Table d'origine : tapis vu de dessus, mes cartes, barre d'action.
  List<Widget> _classic(
    TableStatePayload t,
    SeatState? me,
    TableCommands c,
    ActionRequestPayload? request,
    bool reduced,
  ) => [
    Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: AnimatedPokerTable(
          ui: ui,
          reducedMotion: reduced,
          haptics: haptics && !ui.spectator,
          onSound: onSound,
        ),
      ),
    ),
    if (ui.spectator)
      const _Banner(icon: Icons.visibility, text: Textes.spectator)
    else ...[
      if (me != null && me.absent && !t.isOver && !ui.canAskRebuy)
        _Banner(
          icon: Icons.hourglass_bottom,
          text: Textes.youAreAway,
          action: Textes.imBack,
          onAction: c.sitBack,
        ),
      if (ui.canAskRebuy)
        _Banner(
          icon: Icons.replay,
          text: Textes.youAreOut,
          action: Textes.askRebuy,
          onAction: c.askRebuy,
        )
      else if (ui.rebuyAsked)
        const _Banner(icon: Icons.hourglass_top, text: Textes.rebuyAsked),
      if (ui.canShowCards)
        _Banner(
          icon: Icons.visibility_outlined,
          text: Textes.showCardsAsk,
          action: Textes.showCards,
          onAction: () => c.showHand(t.handNumber),
        ),
      _MyArea(ui: ui, haptics: haptics, onLook: c.look),
      if (request != null)
        ActionBar(
          request: request,
          bigBlind: ui.blinds.bigBlind,
          haptics: haptics,
          onAction: c.act,
        ),
    ],
  ];
}

/// Texte de ma banque de temps (fonction pure, testée), ou `null` si elle
/// est désactivée ou sans objet (spectateur, éliminé, partie finie).
String? timeBankText(TableUi ui) {
  final me = ui.me;
  if (ui.config.timeBank == Duration.zero || me == null || ui.table.isOver) {
    return null;
  }
  if (me.status == SeatStatus.eliminated) return null;
  final turn = ui.table.turn;
  if (turn != null && turn.seat == me.seat && turn.usingTimeBank) {
    return Textes.timeBankInUse;
  }
  if (me.timeBankMs <= 0) return Textes.timeBankEmpty;
  return Textes.timeBankLeft(
    formatDuration(Duration(milliseconds: me.timeBankMs)),
  );
}

/// Barre du haut : niveau, prochain niveau, numéro de main, menu.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.ui,
    required this.onPause,
    required this.onSettings,
    required this.onDesign,
    required this.onHistory,
    required this.onPlayers,
    required this.onQuit,
  });

  final TableUi ui;
  final VoidCallback? onPause;
  final VoidCallback onSettings;
  final VoidCallback? onDesign;
  final VoidCallback? onHistory;
  final VoidCallback? onPlayers;
  final VoidCallback onQuit;

  @override
  Widget build(BuildContext context) {
    final t = ui.table;
    final theme = Theme.of(context);
    return Container(
      color: AppColors.panel,
      padding: const EdgeInsets.fromLTRB(12, 4, 0, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  Textes.levelBanner(
                    t.level.index + 1,
                    formatBlinds(ui.blinds),
                  ),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppColors.gold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                LevelClock(ui: ui),
              ],
            ),
          ),
          if (t.handNumber > 0)
            Text(
              Textes.handNumber(t.handNumber),
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.textMuted,
              ),
            ),
          if (onPause != null)
            IconButton(
              tooltip: t.paused ? Textes.resume : Textes.pause,
              onPressed: onPause,
              icon: Icon(t.paused ? Icons.play_arrow : Icons.pause),
            ),
          PopupMenuButton<VoidCallback>(
            tooltip: Textes.menu,
            icon: const Icon(Icons.more_vert),
            onSelected: (action) => action(),
            itemBuilder: (context) => [
              if (onDesign != null)
                PopupMenuItem(
                  value: onDesign,
                  child: const Text(Textes.chooseDesign),
                ),
              PopupMenuItem(
                value: onSettings,
                child: const Text(Textes.settingsTitle),
              ),
              if (onHistory != null)
                PopupMenuItem(
                  value: onHistory,
                  child: const Text(Textes.history),
                ),
              if (onPlayers != null)
                PopupMenuItem(
                  value: onPlayers,
                  child: const Text(Textes.kickPlayer),
                ),
              PopupMenuItem(
                value: onQuit,
                child: Text(ui.isHost ? Textes.closeTable : Textes.leaveTable),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Texte du prochain niveau (fonction pure, testée), ou `null` s'il n'y en
/// a pas.
String? nextLevelText(LevelInfo level, int? remainingMs) {
  final next = level.next;
  if (next == null) return null;
  if (level.pendingIndex > level.index) {
    return Textes.nextLevelPending(formatBlinds(next));
  }
  if (remainingMs == null) return null;
  return Textes.nextLevel(formatBlinds(next), formatClock(remainingMs));
}

/// Compte à rebours du niveau de blinds, rafraîchi chaque seconde.
class LevelClock extends StatefulWidget {
  /// Crée le compte à rebours.
  const LevelClock({required this.ui, super.key});

  /// Données de la table.
  final TableUi ui;

  @override
  State<LevelClock> createState() => _LevelClockState();
}

class _LevelClockState extends State<LevelClock> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.ui.table.level;
    final endsAt = level.endsAt;
    final remaining = widget.ui.table.paused || endsAt == null
        ? level.remainingMs
        : widget.ui.remainingMs(endsAt);
    final text = nextLevelText(level, remaining);
    if (text == null) return const SizedBox.shrink();
    return Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: AppColors.textMuted,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Mes cartes et le texte d'état sous la table.
class _MyArea extends StatelessWidget {
  const _MyArea({
    required this.ui,
    required this.haptics,
    required this.onLook,
  });

  final void Function({required bool looking}) onLook;

  final TableUi ui;
  final bool haptics;

  @override
  Widget build(BuildContext context) {
    final t = ui.table;
    final cards = ui.myCards;
    final me = ui.me;
    final turnSeat = t.turn?.seat;
    final String status;
    if (t.isOver) {
      status = Textes.gameOver;
    } else if (ui.currentRequest != null) {
      status = Textes.yourTurn;
    } else if (turnSeat != null && t.phase == WirePhase.betting) {
      status = Textes.waitingFor(ui.seat(turnSeat)?.pseudo ?? '…');
    } else if (t.phase == WirePhase.complete) {
      status = Textes.nextHandSoon;
    } else {
      status = '';
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cards != null)
            MyHand(
              key: ValueKey('hand-${t.handNumber}'),
              cards: cards,
              board: t.board,
              folded: me?.status == SeatStatus.folded,
              haptics: haptics,
              onLook: onLook,
              style: ui.styleOf(ui.mySeat),
            ),
          if (status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  status,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: ui.currentRequest != null
                        ? AppColors.gold
                        : AppColors.text,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          if (timeBankText(ui) case final bank?)
            Text(
              bank,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: bank == Textes.timeBankInUse
                    ? AppColors.timerBank
                    : AppColors.textMuted,
              ),
            ),
        ],
      ),
    );
  }
}

/// Bandeau d'information sous la barre du haut ou au-dessus de mes cartes.
class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? action;
  final Object? Function()? onAction;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.panel,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
            if (action != null && onAction != null)
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => onAction!(),
                child: Text(action!),
              ),
          ],
        ),
      ),
    );
  }
}

/// Voile de la pause.
class _PauseVeil extends StatelessWidget {
  const _PauseVeil({required this.isHost, this.onResume});

  final bool isHost;
  final Object? Function()? onResume;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.7),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.pause_circle, size: 64, color: AppColors.gold),
              const SizedBox(height: 12),
              Text(Textes.paused, style: theme.textTheme.headlineSmall),
              if (!isHost) ...[
                const SizedBox(height: 8),
                const Text(Textes.pausedByHost),
              ],
              if (onResume != null) ...[
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => onResume!(),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text(Textes.resume),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Montre son contenu après un délai, ou dès qu'on touche l'écran.
class _LateReveal extends StatefulWidget {
  const _LateReveal({required this.delay, required this.child});

  final Duration delay;
  final Widget child;

  @override
  State<_LateReveal> createState() => _LateRevealState();
}

class _LateRevealState extends State<_LateReveal> {
  late bool _shown = widget.delay == Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!_shown) _timer = Timer(widget.delay, _reveal);
  }

  void _reveal() {
    if (mounted) setState(() => _shown = true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _shown
      ? widget.child
      : Semantics(
          button: true,
          label: Textes.gameOver,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _reveal,
          ),
        );
}
