import 'dart:io';

/// Adresse IPv4 locale candidate pour accueillir les joueurs.
final class LocalAddress {
  /// Crée l'adresse.
  const LocalAddress(this.interfaceName, this.address);

  /// Nom de l'interface (`wlan0`, `en0`, `ap0`…).
  final String interfaceName;

  /// Adresse IPv4.
  final String address;

  /// Probablement une interface Wi-Fi ou point d'accès (proposée en premier).
  bool get looksWireless => RegExp(
    r'^(wlan|en0|en1|ap|swlan|wl|wi-?fi|bridge100)',
    caseSensitive: false,
  ).hasMatch(interfaceName);

  /// Carte virtuelle d'un ordinateur (machine virtuelle, VPN), que les
  /// téléphones ne peuvent en général pas joindre : proposée en dernier.
  bool get looksVirtual => RegExp(
    r'(vethernet|virtualbox|vmware|hyper-v|wsl|docker|vpn|tailscale|zerotier|'
    r'hamachi|wireguard|tap-|^tun)',
    caseSensitive: false,
  ).hasMatch(interfaceName);

  @override
  String toString() => '$address ($interfaceName)';
}

/// Adresses IPv4 de cet appareil (hors boucle locale et adresses
/// auto-attribuées 169.254.x.x), les interfaces Wi-Fi d'abord.
Future<List<LocalAddress>> listLocalAddresses() async {
  final List<NetworkInterface> interfaces;
  try {
    interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
  } on SocketException {
    return const [];
  }
  final result = [
    for (final i in interfaces)
      for (final a in i.addresses)
        if (!a.address.startsWith('169.254.')) LocalAddress(i.name, a.address),
  ];
  return result..sort(compareLocalAddresses);
}

/// Ordre de proposition : Wi-Fi d'abord, cartes virtuelles en dernier.
int compareLocalAddresses(LocalAddress a, LocalAddress b) {
  if (a.looksVirtual != b.looksVirtual) return a.looksVirtual ? 1 : -1;
  if (a.looksWireless != b.looksWireless) return a.looksWireless ? -1 : 1;
  return a.interfaceName.compareTo(b.interfaceName);
}
