import 'dart:convert';
import 'dart:typed_data';

import '../crypto/bytes.dart';
import '../crypto/fingerprint.dart';
import '../crypto/key_exchange.dart';
import '../util/json_fields.dart';
import 'constants.dart';
import 'ids.dart';

/// Sécurité du point d'accès Wi-Fi annoncé dans le QR code.
enum WifiSecurity {
  /// WPA2-PSK.
  wpa2('wpa2'),

  /// WPA3-SAE.
  wpa3('wpa3'),

  /// Mode de transition WPA2/WPA3.
  wpa3Transition('wpa3t');

  const WifiSecurity(this.wire);

  /// Nom de transport.
  final String wire;

  /// Lit une valeur ; lève une [FormatException] si elle est inconnue.
  static WifiSecurity fromWire(String wire) => values.firstWhere(
    (s) => s.wire == wire,
    orElse: () => throw FormatException('Sécurité Wi-Fi inconnue : $wire'),
  );
}

/// QR code d'une version de protocole que cette application ne parle pas.
final class JoinInfoVersionException implements Exception {
  /// Crée l'erreur.
  const JoinInfoVersionException(this.version);

  /// Version annoncée par le QR code.
  final int version;

  /// Message pour l'utilisateur.
  String get messageFr =>
      'Ce QR code vient d\'une autre version de Poker Local (v$version). '
      "Mettez à jour l'application sur tous les téléphones.";

  @override
  String toString() => 'JoinInfoVersionException(v$version)';
}

/// Contenu du QR code de la table : réseau à rejoindre, adresse de l'hôte et
/// clé publique de la table.
final class JoinInfo {
  /// Crée les informations de connexion ; lève une [FormatException] si
  /// elles sont incohérentes.
  JoinInfo({
    this.version = protocolVersion,
    this.ssid,
    this.password,
    this.security,
    required this.ip,
    required this.port,
    required this.tableId,
    required List<int> hostPublicKey,
  }) : hostPublicKey = Uint8List.fromList(hostPublicKey) {
    _validate();
  }

  /// Lit le texte d'un QR code.
  ///
  /// Lève [JoinInfoVersionException] si la version n'est pas prise en
  /// charge, et [FormatException] si le contenu est invalide.
  factory JoinInfo.parse(String text) {
    if (text.length > 1024) throw const FormatException('QR code trop long');
    final JsonMap json;
    try {
      json = asJsonMap(jsonDecode(text), 'QR code');
    } on FormatException {
      throw const FormatException("Ce QR code n'est pas celui d'une table.");
    }
    final v = json['v'];
    if (v is! int) {
      throw const FormatException("Ce QR code n'est pas celui d'une table.");
    }
    if (v < minProtocolVersion || v > maxProtocolVersion) {
      throw JoinInfoVersionException(v);
    }
    final sec = json.optString('sec', maxLength: 8);
    return JoinInfo(
      version: v,
      ssid: json.optString('ssid', maxLength: 64),
      password: json.optString('pwd', maxLength: 64),
      security: sec == null ? null : WifiSecurity.fromWire(sec),
      ip: json.reqString('ip', maxLength: 64),
      port: json.reqInt('port'),
      tableId: json.reqString('tableId', maxLength: 16),
      hostPublicKey: decodeBase64Url(
        json.reqString('hostPubKey', maxLength: 64),
      ),
    );
  }

  /// Lit l'adresse de la version navigateur (voir [webUri]).
  ///
  /// Lève une [FormatException] si [uri] n'est pas celle d'une table.
  factory JoinInfo.fromWebUri(Uri uri) {
    final parts = uri.fragment.split('.');
    if (parts.length != 2) {
      throw const FormatException("Cette adresse n'est pas celle d'une table.");
    }
    return JoinInfo(
      ip: uri.host,
      port: uri.port,
      tableId: parts.first,
      hostPublicKey: decodeBase64Url(parts.last),
    );
  }

  /// Version du protocole de l'hôte.
  final int version;

  /// Nom du réseau Wi-Fi à rejoindre, ou `null` (même Wi-Fi, ou hôte iOS).
  final String? ssid;

  /// Mot de passe du réseau, ou `null`.
  final String? password;

  /// Sécurité du réseau, ou `null`.
  final WifiSecurity? security;

  /// Adresse IPv4 de l'hôte sur ce réseau.
  final String ip;

  /// Port d'écoute de l'hôte.
  final int port;

  /// Identifiant de la table.
  final String tableId;

  /// Clé publique X25519 de la table (32 octets).
  final Uint8List hostPublicKey;

  /// Vrai si le client doit d'abord rejoindre un réseau Wi-Fi.
  bool get hasWifi => ssid != null;

  /// Code de vérification de 8 caractères (saisie manuelle).
  String get verificationCodeText => verificationCode(hostPublicKey, tableId);

  /// Texte JSON à mettre dans le QR code.
  String encode() => jsonEncode({
    'v': version,
    'ssid': ssid,
    'pwd': password,
    'sec': security?.wire,
    'ip': ip,
    'port': port,
    'tableId': tableId,
    'hostPubKey': encodeBase64Url(hostPublicKey),
  });

  /// Adresse à ouvrir dans un navigateur : l'hôte y sert l'appli. Table et
  /// clé sont dans le fragment, que le navigateur n'envoie pas en clair.
  Uri get webUri => Uri(
    scheme: 'http',
    host: ip,
    port: port,
    path: '/',
    fragment: '$tableId.${encodeBase64Url(hostPublicKey)}',
  );

  /// Texte d'un QR code qui propose de rejoindre le Wi-Fi depuis l'appareil
  /// photo du téléphone, ou `null` s'il n'y a pas de Wi-Fi à rejoindre.
  String? get wifiQrText {
    final name = ssid;
    if (name == null) return null;
    String escape(String text) =>
        text.replaceAllMapped(RegExp(r'[\\;,:"]'), (match) => '\\${match[0]}');
    final pwd = password;
    return pwd == null
        ? 'WIFI:T:nopass;S:${escape(name)};;'
        // « WPA » couvre WPA2 et WPA3 dans ce format.
        : 'WIFI:T:WPA;S:${escape(name)};P:${escape(pwd)};;';
  }

  void _validate() {
    if (!isValidIPv4(ip)) {
      throw FormatException('Adresse IP invalide : $ip');
    }
    if (port < 1 || port > 65535) {
      throw FormatException('Port invalide : $port');
    }
    if (!isValidTableId(tableId)) {
      throw FormatException('Identifiant de table invalide : $tableId');
    }
    if (hostPublicKey.length != x25519KeyLength) {
      throw const FormatException("Clé de l'hôte invalide.");
    }
    final name = ssid;
    if (name == null) {
      if (password != null || security != null) {
        throw const FormatException('Mot de passe Wi-Fi sans nom de réseau.');
      }
      return;
    }
    final nameBytes = utf8.encode(name).length;
    if (nameBytes < 1 || nameBytes > 32) {
      throw const FormatException('Nom de réseau Wi-Fi invalide.');
    }
    final pwd = password;
    if (pwd != null && (pwd.length < 8 || pwd.length > 63)) {
      throw const FormatException('Mot de passe Wi-Fi invalide (8 à 63).');
    }
    if (pwd == null && security != null) {
      throw const FormatException('Réseau sécurisé sans mot de passe.');
    }
  }
}

/// Vrai si [text] est une adresse IPv4 en notation décimale pointée.
bool isValidIPv4(String text) {
  final parts = text.split('.');
  if (parts.length != 4) return false;
  for (final p in parts) {
    if (!RegExp(r'^(0|[1-9][0-9]{0,2})$').hasMatch(p)) return false;
    if (int.parse(p) > 255) return false;
  }
  return true;
}
