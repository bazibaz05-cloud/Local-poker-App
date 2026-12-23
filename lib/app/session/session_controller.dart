import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:poker_engine/poker_engine.dart';

import '../../network/network.dart';
import '../../platform/hotspot_channel.dart';
import '../../platform/platform_error.dart';
import '../../platform/platform_providers.dart';
import '../../platform/wifi_channel.dart';
import '../settings/local_store.dart';
import '../settings/settings_controller.dart';
import '../web/web_page_files.dart';
import 'client_view.dart';
import 'host_session.dart';

/// Rôle de ce téléphone dans la session en cours.
enum SessionRole {
  /// Aucune table.
  none,

  /// Ce téléphone héberge la table (et y joue ou non).
  host,

  /// Ce téléphone a rejoint la table d'un autre.
  player,

  /// Partie de démonstration contre des bots, hébergée ici.
  demo,
}

/// Alerte réseau à montrer pendant la session.
enum NetworkAlert {
  /// Rien à signaler.
  none,

  /// Hôte : le système a arrêté le point d'accès de ce téléphone.
  hotspotStopped,

  /// Joueur : le Wi-Fi de la table a été perdu.
  wifiLost,
}

/// Étape « rejoindre le Wi-Fi de la table » d'une tentative d'entrée.
enum WifiStep {
  /// Pas de Wi-Fi à rejoindre (même Wi-Fi, saisie manuelle).
  none,

  /// Demande en cours auprès du système.
  connecting,

  /// Wi-Fi rejoint.
  done,

  /// Échec : le joueur peut réessayer ou se connecter lui-même.
  failed,
}

/// Tentative d'entrée à une table, gardée pour « Réessayer ».
final class JoinAttempt {
  /// Crée la tentative.
  const JoinAttempt({
    required this.target,
    required this.pseudo,
    this.info,
    this.wifi = WifiStep.none,
    this.wifiError,
  });

  /// Hôte visé.
  final HostTarget target;

  /// Pseudo choisi.
  final String pseudo;

  /// QR code scanné (absent en saisie manuelle).
  final JoinInfo? info;

  /// Étape Wi-Fi.
  final WifiStep wifi;

  /// Cause de l'échec de l'étape Wi-Fi.
  final String? wifiError;

  /// Nom du Wi-Fi à rejoindre, s'il y en a un.
  String? get ssid => info?.ssid;

  /// Copie modifiée.
  JoinAttempt copyWith({WifiStep? wifi, String? wifiError}) => JoinAttempt(
    target: target,
    pseudo: pseudo,
    info: info,
    wifi: wifi ?? this.wifi,
    wifiError: wifiError,
  );
}

/// Session en cours : table hébergée et/ou connexion de joueur.
final class SessionState {
  /// Crée l'état.
  const SessionState({
    this.role = SessionRole.none,
    this.host,
    this.client,
    this.bots = const [],
    this.joining,
    this.alert = NetworkAlert.none,
  });

  /// Pas de session.
  static const none = SessionState();

  /// Rôle de ce téléphone.
  final SessionRole role;

  /// Table hébergée ici (hôte ou démo).
  final HostSession? host;

  /// Connexion du joueur de ce téléphone (absente si l'hôte ne joue pas).
  final PokerClient? client;

  /// Bots de la démo.
  final List<BotClient> bots;

  /// Tentative d'entrée (joueur) : cible, pseudo, étape Wi-Fi.
  final JoinAttempt? joining;

  /// Alerte réseau en cours.
  final NetworkAlert alert;

  /// Vrai si ce téléphone a les commandes de l'hôte.
  bool get isHost => host != null;

  /// Copie avec une autre tentative d'entrée.
  SessionState withJoining(JoinAttempt? attempt) => SessionState(
    role: role,
    host: host,
    client: client,
    bots: bots,
    joining: attempt,
    alert: alert,
  );

  /// Copie avec une autre alerte réseau.
  SessionState withAlert(NetworkAlert value) => SessionState(
    role: role,
    host: host,
    client: client,
    bots: bots,
    joining: joining,
    alert: value,
  );
}

/// Session en cours.
final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

/// Vue de la table du joueur de ce téléphone (`null` sans connexion).
final clientViewProvider = NotifierProvider<ClientViewController, ClientView?>(
  ClientViewController.new,
);

/// Vue de l'hôte (salon, table publique), `null` si ce téléphone n'héberge
/// pas la table.
final hostViewProvider = NotifierProvider<HostViewController, HostView?>(
  HostViewController.new,
);

/// L'hôte autorise les designs débutant (vrai hors d'une table).
final beginnerDesignsProvider = Provider<bool>((ref) {
  final session = ref.watch(sessionProvider);
  ref.watch(clientViewProvider.select((v) => (v?.playerId, v?.game)));
  final config =
      session.client?.model.joinAck?.config ?? session.host?.host.config;
  return config?.beginnerDesigns ?? true;
});

/// Session enregistrée pouvant être reprise (« Reprendre la partie »).
final savedSessionProvider = Provider<SavedSession?>((ref) {
  ref.watch(sessionProvider);
  return SessionController.readSaved(ref.read(localStoreProvider));
});

/// Crée, rejoint et termine les sessions.
final class SessionController extends Notifier<SessionState> {
  /// Clé de stockage de la session à reprendre.
  static const savedKey = 'session';

  /// Durée au-delà de laquelle une session enregistrée n'est plus proposée.
  static const savedLifetime = Duration(hours: 12);

  StreamSubscription<ClientEvent>? _saver;
  late WifiChannel _wifi;
  late HotspotChannel _hotspot;
  var _current = SessionState.none;
  StreamSubscription<void>? _alertSub;

  @override
  SessionState build() {
    // Lus ici : `ref` n'est plus utilisable pendant la destruction.
    _wifi = ref.read(wifiChannelProvider);
    _hotspot = ref.read(hotspotChannelProvider);
    ref.onDispose(() => unawaited(_teardown(_current)));
    ref.listen(
      settingsProvider.select((s) => s.style),
      (_, style) => _current.client?.style = style,
    );
    return SessionState.none;
  }

  @override
  set state(SessionState value) {
    _current = value;
    super.state = value;
  }

  /// Client qui annonce mon apparence.
  PokerClient _newClient({WireConnector connector = connectWebSocket}) =>
      PokerClient(connector: connector)
        ..style = ref.read(settingsProvider).style;

  LocalStore get _store => ref.read(localStoreProvider);

  /// Héberge une table. Si [playing], ce téléphone y prend place sous
  /// [pseudo] en se connectant en boucle locale (décision D10).
  Future<void> createTable({
    required TableConfig config,
    required HostNetwork network,
    required bool playing,
    required String pseudo,
  }) async {
    await end();
    final host = await HostSession.start(
      config: config,
      network: network,
      webPage: await ref.read(webPageProvider.future),
    );
    if (network.hotspot) {
      _watchAlert(_hotspot.stopped, NetworkAlert.hotspotStopped);
    }
    if (!playing) {
      state = SessionState(role: SessionRole.host, host: host);
      return;
    }
    final client = _newClient();
    state = SessionState(role: SessionRole.host, host: host, client: client);
    try {
      final ack = await client.join(host.loopbackTarget, pseudo);
      host.host.markHostPlayer(ack.playerId);
    } on Object {
      await end();
      rethrow;
    }
  }

  /// Rejoint la table d'un QR code : d'abord son Wi-Fi s'il en annonce un
  /// (sauf [skipWifi] : le joueur s'y est connecté lui-même), puis la table.
  ///
  /// Le futur échoue avec une [ClientFailure] ; l'échec reste aussi visible
  /// dans [clientViewProvider] (ou dans [SessionState.joining] pour le
  /// Wi-Fi, sans lever d'erreur).
  Future<void> joinWithInfo(
    JoinInfo info,
    String pseudo, {
    bool skipWifi = false,
  }) async {
    await end();
    var attempt = JoinAttempt(
      target: HostTarget.fromJoinInfo(info),
      pseudo: pseudo,
      info: info,
    );
    final wifi = _wifi;
    final ssid = info.ssid;
    if (ssid != null && !skipWifi && wifi.isSupported) {
      attempt = attempt.copyWith(wifi: WifiStep.connecting);
      state = SessionState(role: SessionRole.player, joining: attempt);
      try {
        await wifi.connect(
          ssid: ssid,
          password: info.password,
          security: info.security,
        );
      } on PlatformFailure catch (e) {
        if (!identical(state.joining, attempt)) return;
        state = SessionState(
          role: SessionRole.player,
          joining: attempt.copyWith(
            wifi: WifiStep.failed,
            wifiError: e.messageFr,
          ),
        );
        return;
      }
      // Abandon pendant la demande : on rend le réseau.
      if (!identical(state.joining, attempt)) {
        await wifi.release();
        return;
      }
      attempt = attempt.copyWith(wifi: WifiStep.done);
    } else {
      await wifi.bindToCurrentWifi();
    }
    await _joinTarget(attempt);
  }

  /// Rejoint la table [target] (saisie manuelle) sous [pseudo].
  Future<void> join(HostTarget target, String pseudo) async {
    await end();
    await _wifi.bindToCurrentWifi();
    await _joinTarget(JoinAttempt(target: target, pseudo: pseudo));
  }

  /// Recommence la dernière tentative d'entrée (en gardant le Wi-Fi déjà
  /// rejoint).
  Future<void> retryJoin() async {
    final attempt = state.joining;
    if (attempt == null) return;
    final info = attempt.info;
    if (attempt.wifi == WifiStep.done) {
      await end(releaseWifi: false);
      await _joinTarget(attempt);
    } else if (info != null) {
      await joinWithInfo(info, attempt.pseudo);
    } else {
      await join(attempt.target, attempt.pseudo);
    }
  }

  /// Le joueur a rejoint le Wi-Fi lui-même (après un échec de l'étape
  /// Wi-Fi) : on passe directement à la table.
  Future<void> continueWithoutWifi() async {
    final attempt = state.joining;
    if (attempt == null) return;
    await end();
    await _wifi.bindToCurrentWifi();
    await _joinTarget(attempt.copyWith(wifi: WifiStep.none));
  }

  /// Rejoint à nouveau le Wi-Fi de la table (perdu en cours de partie),
  /// puis relance la connexion. Renvoie le message d'erreur, ou `null`.
  Future<String?> reconnectWifi() async {
    final attempt = state.joining;
    final info = attempt?.info;
    final ssid = info?.ssid;
    if (attempt == null || info == null || ssid == null) return null;
    try {
      await _wifi.connect(
        ssid: ssid,
        password: info.password,
        security: info.security,
      );
    } on PlatformFailure catch (e) {
      return e.messageFr;
    }
    if (!identical(state.joining, attempt)) return null;
    state = state
        .withJoining(attempt.copyWith(wifi: WifiStep.done))
        .withAlert(NetworkAlert.none);
    final client = state.client;
    if (client?.session != null) {
      client!.retryNow();
    } else {
      await retryJoin();
    }
    return null;
  }

  Future<void> _joinTarget(JoinAttempt attempt) async {
    final client = _newClient();
    state = SessionState(
      role: SessionRole.player,
      client: client,
      joining: attempt,
    );
    if (attempt.wifi == WifiStep.done) {
      _watchAlert(_wifi.lost, NetworkAlert.wifiLost);
    }
    _watchForResume(client);
    await client.join(attempt.target, attempt.pseudo);
  }

  /// Reprend une session enregistrée.
  Future<void> resumeSaved(SavedSession saved) async {
    await end(forgetSaved: false);
    await _wifi.bindToCurrentWifi();
    final client = _newClient();
    state = SessionState(role: SessionRole.player, client: client);
    _watchForResume(client);
    try {
      await client.resume(saved);
    } on ClientFailure catch (e) {
      if (e.code?.endsSession ?? false) await _store.remove(savedKey);
      rethrow;
    }
  }

  /// Lance une partie de démonstration contre [botCount] bots.
  Future<void> startDemo({required String pseudo, int botCount = 5}) async {
    await end();
    final host = await HostSession.start(
      config: TableConfig(
        startingStack: 1500,
        levelDuration: const Duration(minutes: 5),
        timeBank: const Duration(seconds: 30),
      ),
      network: const HostNetwork(ip: '127.0.0.1'),
      offline: true,
    );
    final connector = host.server.connectInMemory;
    final client = _newClient(connector: connector);
    final random = Random();
    final strategies = BotStrategy.all.values.toList();
    final names = [..._botNames]..shuffle(random);
    final bots = [
      for (var i = 0; i < botCount.clamp(1, 7); i++)
        BotClient(
          name: names[i],
          strategy: strategies[random.nextInt(strategies.length)](),
          random: Random(random.nextInt(1 << 31)),
          ledger: SimulationLedger(),
          clock: SystemClock(),
          timings: const ClientTimings(),
          actionTimeout: host.host.config.actionTimeout,
          thinkTime: const Duration(milliseconds: 2500),
          friend: pseudo,
          style: PlayerStyle.random(random),
          connector: connector,
        ),
    ];
    state = SessionState(
      role: SessionRole.demo,
      host: host,
      client: client,
      bots: bots,
    );
    try {
      final ack = await client.join(host.loopbackTarget, pseudo);
      host.host.markHostPlayer(ack.playerId);
      await Future.wait([for (final b in bots) b.join(host.loopbackTarget)]);
      host.host.startGame();
    } on Object {
      await end();
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Commandes de l'hôte (appels directs, décision D10)
  // ---------------------------------------------------------------------------

  /// Lance la partie (ou une nouvelle partie après la fin).
  void startGame() => state.host?.host.startGame();

  /// Met en pause.
  bool pause() => state.host?.host.pause() ?? false;

  /// Reprend après une pause.
  bool resume() => state.host?.host.resume() ?? false;

  /// Exclut un joueur.
  void kick(String playerId) => state.host?.host.kick(playerId);

  /// Accepte ou refuse la nouvelle chance d'un joueur.
  void answerRebuy(String playerId, {required bool accept}) {
    final host = state.host?.host;
    accept ? host?.acceptRebuy(playerId) : host?.refuseRebuy(playerId);
  }

  // ---------------------------------------------------------------------------
  // Commandes du joueur
  // ---------------------------------------------------------------------------

  /// Envoie une action en réponse à la demande en cours.
  bool act(PlayerAction action) {
    final client = state.client;
    final request = client?.model.request;
    if (client == null || request == null) return false;
    // Le client émet `ActionSent` : la vue se met à jour d'elle-même.
    return client.sendAction(
      PlayerActionPayload.fromAction(
        requestId: request.requestId,
        handNumber: request.handNumber,
        action: action,
      ),
    );
  }

  /// « Je suis de retour ».
  bool sitBack() => state.client?.sitBack() ?? false;

  /// Je regarde mes cartes, ou j'arrête : les autres voient un œil.
  void look({required bool looking}) => state.client?.look(looking: looking);

  /// Montre un geste à toute la table.
  bool gesture(TableGesture gesture) => state.client?.gesture(gesture) ?? false;

  /// Montre mes cartes de la main [handNumber], entre deux mains.
  bool showHand(int handNumber) => state.client?.showHand(handNumber) ?? false;

  /// Éliminé, je demande une nouvelle chance à l'hôte.
  bool askRebuy() => state.client?.askRebuy() ?? false;

  /// Nouvelle tentative de connexion immédiate.
  void retryNow() => state.client?.retryNow();

  /// L'appli revient au premier plan : la connexion est vérifiée (ou
  /// relancée) sans attendre le chien de garde.
  void onAppResumed() => state.client?.onForeground();

  /// Montre [alert] à chaque événement de [events] (point d'accès arrêté,
  /// Wi-Fi perdu), jusqu'à la fin de la session.
  void _watchAlert(Stream<void> events, NetworkAlert alert) {
    unawaited(_alertSub?.cancel());
    _alertSub = events.listen((_) {
      if (state.role != SessionRole.none) state = state.withAlert(alert);
    });
  }

  /// Termine la session : quitte la table, ferme la table hébergée, rend
  /// le Wi-Fi demandé (sauf [releaseWifi] faux).
  Future<void> end({bool forgetSaved = true, bool releaseWifi = true}) async {
    final previous = state;
    if (previous.role == SessionRole.none) return;
    state = SessionState.none;
    if (forgetSaved) await _store.remove(savedKey);
    await _teardown(previous, releaseWifi: releaseWifi);
  }

  Future<void> _teardown(SessionState s, {bool releaseWifi = true}) async {
    await _saver?.cancel();
    _saver = null;
    await _alertSub?.cancel();
    _alertSub = null;
    for (final bot in s.bots) {
      await bot.stop();
    }
    await s.client?.leave();
    await s.host?.close();
    if (s.host?.network.hotspot ?? false) await _hotspot.stop();
    if (releaseWifi && s.joining?.wifi == WifiStep.done) await _wifi.release();
  }

  /// Enregistre la session à chaque entrée à la table, pour pouvoir la
  /// reprendre si l'appli est fermée ; l'oublie à la fin de la partie.
  void _watchForResume(PokerClient client) {
    unawaited(_saver?.cancel());
    var forgotten = false;
    void save() {
      forgotten = false;
      final session = client.session;
      if (session == null) return;
      unawaited(
        _store.write(
          savedKey,
          jsonEncode({
            ...session.toJson(),
            'savedAt': DateTime.now().millisecondsSinceEpoch,
          }),
        ),
      );
    }

    _saver = client.events.listen((event) {
      switch (event) {
        case StatusChanged(status: ConnectionStatus.connected):
          save();
        case MessageReceived(change: ModelChange(type: MessageType.gameOver)):
          forgotten = true;
          unawaited(_store.remove(savedKey));
        case MessageReceived(
              change: ModelChange(payload: TableStatePayload(isOver: false)),
            )
            when forgotten:
          // Un joueur est revenu : la partie continue.
          save();
        default:
      }
    });
  }

  /// Session enregistrée encore valable, ou `null`.
  static SavedSession? readSaved(LocalStore store) {
    final json = readJsonObject(store, savedKey);
    if (json == null) return null;
    final savedAt = json['savedAt'];
    if (savedAt is! int ||
        DateTime.now().millisecondsSinceEpoch - savedAt >
            savedLifetime.inMilliseconds) {
      return null;
    }
    try {
      return SavedSession.fromJson(json);
    } on FormatException {
      return null;
    }
  }

  static const _botNames = [
    'Camille',
    'Léo',
    'Inès',
    'Hugo',
    'Zoé',
    'Malik',
    'Nina',
    'Sacha',
  ];
}

/// Tient [ClientView] à jour à partir des événements du client.
final class ClientViewController extends Notifier<ClientView?> {
  var _serial = 0;

  @override
  ClientView? build() {
    final client = ref.watch(sessionProvider.select((s) => s.client));
    if (client == null) return null;
    final subscription = client.events.listen(
      (_) => state = ClientView.of(client, ++_serial),
    );
    ref.onDispose(() => unawaited(subscription.cancel()));
    return ClientView.of(client, ++_serial);
  }
}

/// Ce que voit l'hôte : salon, table publique, pause.
final class HostView {
  /// Crée la vue.
  const HostView({
    required this.serial,
    required this.session,
    required this.lobby,
    required this.table,
    required this.gameOver,
    required this.paused,
    this.looking = const {},
    this.gestures = const {},
    this.rebuyAsks = const [],
    this.styles = const {},
  });

  /// Numéro de la photographie.
  final int serial;

  /// Table hébergée.
  final HostSession session;

  /// Salon.
  final LobbyStatePayload lobby;

  /// Dernier instantané public.
  final TableStatePayload? table;

  /// Classement de la dernière partie.
  final GameOverPayload? gameOver;

  /// Partie en pause.
  final bool paused;

  /// Sièges des joueurs qui regardent leurs cartes.
  final Set<int> looking;

  /// Dernier geste de chaque siège.
  final Map<int, SeatGesture> gestures;

  /// Joueurs qui demandent une nouvelle chance.
  final List<RebuyAsk> rebuyAsks;

  /// Apparence choisie par chaque joueur, par identifiant.
  final Map<String, PlayerStyle> styles;

  /// Phase de la table.
  TablePhase get phase => lobby.phase;
}

/// Tient [HostView] à jour.
final class HostViewController extends Notifier<HostView?> {
  var _serial = 0;

  @override
  HostView? build() {
    final session = ref.watch(sessionProvider.select((s) => s.host));
    if (session == null) return null;
    final subscription = session.host.changes.listen(
      (_) => state = _view(session),
    );
    ref.onDispose(() => unawaited(subscription.cancel()));
    return _view(session);
  }

  HostView _view(HostSession session) => HostView(
    serial: ++_serial,
    session: session,
    lobby: session.host.lobbyState,
    table: session.host.lastTableState,
    gameOver: session.host.lastGameOver,
    paused: session.host.isPaused,
    looking: session.host.lookingSeats,
    gestures: session.host.gestures,
    rebuyAsks: session.host.rebuyAsks,
    styles: session.host.styles,
  );
}
