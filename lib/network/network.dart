/// Couche réseau de Poker Local, en Dart pur (aucun import Flutter).
///
/// - `protocol/` : messages, trames, codes d'erreur, QR code ;
/// - `crypto/` : X25519, HKDF-SHA256, AES-256-GCM, code de vérification ;
/// - `server/` : `TableHost` (logique de l'hôte) et `PokerServer` (WebSocket) ;
/// - `client/` : `PokerClient`, synchronisation d'horloge, reconnexion ;
/// - `simulation/` : bots et mode chaos.
library;

export 'client/client_table_model.dart';
export 'client/client_timings.dart';
export 'client/clock_sync.dart';
export 'client/poker_client.dart';
export 'client/wire_socket.dart';
export 'crypto/bytes.dart';
export 'crypto/fingerprint.dart';
export 'crypto/key_exchange.dart';
export 'crypto/secure_channel.dart';
export 'protocol/constants.dart';
export 'protocol/engine_wire.dart';
export 'protocol/error_code.dart';
export 'protocol/frame.dart';
export 'protocol/game_payloads.dart';
export 'protocol/ids.dart';
export 'protocol/join_info.dart';
export 'protocol/message.dart';
export 'protocol/message_type.dart';
export 'protocol/player_style.dart';
export 'protocol/session_payloads.dart';
export 'protocol/table_event.dart';
export 'server/host_timings.dart';
export 'server/host_views.dart';
export 'server/poker_server.dart';
export 'server/table_host.dart';
export 'server/web_page.dart';
export 'simulation/bot_client.dart';
export 'simulation/bot_strategy.dart';
export 'simulation/invariants.dart';
export 'simulation/simulation_runner.dart';
export 'util/clock.dart';
export 'util/json_fields.dart';
