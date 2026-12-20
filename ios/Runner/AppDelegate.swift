import Flutter
import NetworkExtension
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PokerLocalChannels") {
      PokerLocalChannels.register(with: registrar)
    }
  }
}

/// Canaux natifs de Poker Local sur iOS.
///
/// - `poker_local/wifi` : rejoindre le Wi-Fi de la table avec
///   `NEHotspotConfiguration` (contrainte C5 : l'entitlement « Hotspot
///   Configuration » exige un compte Apple Developer payant ; sans lui,
///   l'appli se replie sur la connexion manuelle).
/// - `poker_local/device` : écran allumé (`isIdleTimerDisabled`). Le mode
///   silencieux est respecté par la catégorie audio « ambient ».
///
/// Pas de canal `poker_local/hotspot` : iOS ne permet pas de créer un point
/// d'accès par programme (contrainte C1, écran guide côté Dart).
final class PokerLocalChannels: NSObject, FlutterPlugin {
  /// SSID configuré par l'appli, supprimé en fin de partie.
  private var configuredSsid: String?

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = PokerLocalChannels()
    let wifi = FlutterMethodChannel(
      name: "poker_local/wifi", binaryMessenger: registrar.messenger())
    wifi.setMethodCallHandler { call, result in
      instance.handleWifi(call, result: result)
    }
    let device = FlutterMethodChannel(
      name: "poker_local/device", binaryMessenger: registrar.messenger())
    device.setMethodCallHandler { call, result in
      instance.handleDevice(call, result: result)
    }
  }

  // MARK: - Wi-Fi

  private func handleWifi(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "connect":
      guard let args = call.arguments as? [String: Any],
        let ssid = args["ssid"] as? String, !ssid.isEmpty
      else {
        result(FlutterError(code: "GENERIC", message: "Nom du Wi-Fi manquant.", details: nil))
        return
      }
      connect(ssid: ssid, password: args["password"] as? String, result: result)
    case "bindToCurrentWifi":
      // Spécifique à Android : iOS route déjà le réseau local par le Wi-Fi.
      result(false)
    case "release":
      if let ssid = configuredSsid {
        NEHotspotConfigurationManager.shared.removeConfiguration(forSSID: ssid)
        configuredSsid = nil
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func connect(ssid: String, password: String?, result: @escaping FlutterResult) {
    let configuration: NEHotspotConfiguration
    if let password = password, !password.isEmpty {
      // WPA2 et WPA3 (personnel) partagent cette configuration.
      configuration = NEHotspotConfiguration(ssid: ssid, passphrase: password, isWEP: false)
    } else {
      configuration = NEHotspotConfiguration(ssid: ssid)
    }
    // Réseau gardé pendant toute la partie, supprimé à la fin (`release`).
    configuration.joinOnce = false
    NEHotspotConfigurationManager.shared.apply(configuration) { [weak self] error in
      DispatchQueue.main.async {
        guard let error = error as NSError? else {
          // iOS peut répondre « succès » sans avoir rejoint le réseau :
          // le côté Dart vérifie en ouvrant la connexion, avec plusieurs
          // essais.
          self?.configuredSsid = ssid
          result(nil)
          return
        }
        guard error.domain == NEHotspotConfigurationErrorDomain else {
          result(FlutterError(code: "GENERIC", message: error.localizedDescription, details: nil))
          return
        }
        switch NEHotspotConfigurationError(rawValue: error.code) {
        case .alreadyAssociated?:
          // Déjà sur ce Wi-Fi : c'est un succès.
          result(nil)
        case .userDenied?:
          result(FlutterError(code: "USER_REJECTED", message: "Refusé.", details: nil))
        case .internal?:
          // Erreur renvoyée quand l'entitlement « Hotspot Configuration »
          // manque (compte gratuit).
          result(
            FlutterError(
              code: "ENTITLEMENT_MISSING", message: error.localizedDescription, details: nil))
        case .invalid?, .invalidSSID?, .invalidWPAPassphrase?:
          result(FlutterError(code: "GENERIC", message: error.localizedDescription, details: nil))
        default:
          result(
            FlutterError(code: "UNAVAILABLE", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  // MARK: - Appareil

  private func handleDevice(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "keepScreenOn":
      let on = call.arguments as? Bool ?? false
      DispatchQueue.main.async {
        UIApplication.shared.isIdleTimerDisabled = on
      }
      result(nil)
    case "ringerMode":
      // Inutile sur iOS : la catégorie audio « ambient » respecte déjà le
      // bouton silencieux.
      result("normal")
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
