import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'device_channel.dart';
import 'hotspot_channel.dart';
import 'wifi_channel.dart';

/// Canal du point d'accès (remplacé dans les tests).
final hotspotChannelProvider = Provider<HotspotChannel>(
  (ref) => HotspotChannel(),
);

/// Canal Wi-Fi (remplacé dans les tests).
final wifiChannelProvider = Provider<WifiChannel>((ref) => WifiChannel());

/// Canal de l'appareil : écran allumé, mode de sonnerie.
final deviceChannelProvider = Provider<DeviceChannel>((ref) => DeviceChannel());
