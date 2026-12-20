import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:poker_local/network/network.dart';
import 'package:poker_local/platform/device_channel.dart';
import 'package:poker_local/platform/hotspot_channel.dart';
import 'package:poker_local/platform/platform_error.dart';
import 'package:poker_local/platform/wifi_channel.dart';

/// Canal simulé : enregistre les appels et répond avec [reply].
List<MethodCall> mockChannel(
  String name,
  Future<Object?> Function(MethodCall call) reply,
) {
  final calls = <MethodCall>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(MethodChannel(name), (call) {
        calls.add(call);
        return reply(call);
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(name), null),
  );
  return calls;
}

/// Simule un appel du code natif vers Dart sur le canal [name].
Future<void> fromNative(String name, String method, [Object? args]) async {
  const codec = StandardMethodCodec();
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        name,
        codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('point d’accès (Android)', () {
    test('start : identifiants et adresse du point d’accès', () async {
      mockChannel(
        'poker_local/hotspot',
        (call) async => {
          'ssid': 'AndroidShare_1234',
          'password': 'k3y-s3cr3t',
          'security': 'wpa3t',
          'ip': '192.168.43.1',
        },
      );
      final info = await HotspotChannel(android: true).start();
      expect(info.ssid, 'AndroidShare_1234');
      expect(info.password, 'k3y-s3cr3t');
      expect(info.security, WifiSecurity.wpa3Transition);
      expect(info.ip, '192.168.43.1');
    });

    test('erreurs natives traduites en français', () async {
      for (final code in [
        'PERMISSION_DENIED',
        'LOCATION_DISABLED',
        'INCOMPATIBLE_MODE',
        'NO_CHANNEL',
        'NO_IP',
        'GENERIC',
      ]) {
        mockChannel(
          'poker_local/hotspot',
          (call) async => throw PlatformException(code: code, message: 'x'),
        );
        await expectLater(
          HotspotChannel(android: true).start(),
          throwsA(
            isA<PlatformFailure>()
                .having((f) => f.code, 'code', code)
                .having((f) => f.messageFr, 'message', isNot('x')),
          ),
        );
      }
    });

    test('réponse incomplète refusée', () async {
      mockChannel('poker_local/hotspot', (call) async => {'ssid': 'X'});
      await expectLater(
        HotspotChannel(android: true).start(),
        throwsA(
          isA<PlatformFailure>().having((f) => f.code, 'code', 'BAD_REPLY'),
        ),
      );
    });

    test('indisponible hors Android, sans appel natif', () async {
      final calls = mockChannel('poker_local/hotspot', (call) async => null);
      final channel = HotspotChannel(android: false);
      expect(channel.isSupported, isFalse);
      await expectLater(channel.start(), throwsA(PlatformFailure.unsupported));
      await channel.stop();
      expect(calls, isEmpty);
    });

    test('arrêt signalé par le système', () async {
      mockChannel('poker_local/hotspot', (call) async => null);
      final channel = HotspotChannel(android: true);
      final stopped = channel.stopped.first;
      await fromNative('poker_local/hotspot', 'stopped');
      await expectLater(stopped, completes);
    });
  });

  group('Wi-Fi de la table', () {
    test('connect transmet le SSID, le mot de passe et la sécurité', () async {
      final calls = mockChannel('poker_local/wifi', (call) async => null);
      await WifiChannel(android: true).connect(
        ssid: 'Table',
        password: 'secret12',
        security: WifiSecurity.wpa3,
      );
      expect(calls.single.method, 'connect');
      expect(calls.single.arguments, {
        'ssid': 'Table',
        'password': 'secret12',
        'security': 'wpa3',
      });
    });

    test('sécurité absente : WPA2 par défaut', () async {
      final calls = mockChannel('poker_local/wifi', (call) async => null);
      await WifiChannel(
        ios: true,
        android: false,
      ).connect(ssid: 'Table', password: null, security: null);
      expect((calls.single.arguments as Map)['security'], 'wpa2');
    });

    test('refus et entitlement manquant traduits', () async {
      for (final code in [
        'USER_REJECTED',
        'UNAVAILABLE',
        'ENTITLEMENT_MISSING',
        'WIFI_OFF',
      ]) {
        mockChannel(
          'poker_local/wifi',
          (call) async => throw PlatformException(code: code),
        );
        await expectLater(
          WifiChannel(android: true)
              .connect(ssid: 'T', password: 'p', security: WifiSecurity.wpa2),
          throwsA(
            isA<PlatformFailure>()
                .having((f) => f.code, 'code', code)
                .having((f) => f.messageFr, 'message', isNotEmpty),
          ),
        );
      }
    });

    test('liaison au Wi-Fi actuel : Android seulement', () async {
      final calls = mockChannel('poker_local/wifi', (call) async => true);
      expect(await WifiChannel(android: true).bindToCurrentWifi(), isTrue);
      expect(
        await WifiChannel(android: false, ios: true).bindToCurrentWifi(),
        isFalse,
      );
      expect(calls.map((c) => c.method), ['bindToCurrentWifi']);
    });

    test('perte du réseau signalée', () async {
      mockChannel('poker_local/wifi', (call) async => null);
      final channel = WifiChannel(android: true);
      final lost = channel.lost.first;
      await fromNative('poker_local/wifi', 'lost');
      await expectLater(lost, completes);
    });

    test('code natif absent : indisponible', () async {
      await expectLater(
        WifiChannel(
          channel: const MethodChannel('poker_local/absent'),
          android: true,
        ).connect(ssid: 'T', password: null, security: null),
        throwsA(PlatformFailure.unsupported),
      );
    });
  });

  group('appareil', () {
    test('écran allumé et mode sonnerie', () async {
      final calls = mockChannel(
        'poker_local/device',
        (call) async => call.method == 'ringerMode' ? 'vibrate' : null,
      );
      final device = DeviceChannel();
      await device.keepScreenOn(true);
      expect(await device.ringerMode(), RingerMode.vibrate);
      expect(calls.map((c) => (c.method, c.arguments)), [
        ('keepScreenOn', true),
        ('ringerMode', null),
      ]);
    });

    test('changements du mode sonnerie', () async {
      mockChannel('poker_local/device', (call) async => null);
      final device = DeviceChannel();
      final modes = device.ringerModeChanges.take(2).toList();
      await fromNative('poker_local/device', 'ringerModeChanged', 'silent');
      await fromNative('poker_local/device', 'ringerModeChanged', 'normal');
      expect(await modes, [RingerMode.silent, RingerMode.normal]);
    });

    test('sans code natif : mode normal, écran sans effet', () async {
      final device = DeviceChannel(
        channel: const MethodChannel('poker_local/absent'),
      );
      await device.keepScreenOn(true);
      expect(await device.ringerMode(), RingerMode.normal);
    });
  });
}
