package fr.pokerlocal.app

import android.media.AudioManager
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * Activité unique de l'appli. Enregistre les trois canaux natifs
 * (point d'accès, Wi-Fi, appareil) et relaie les réponses aux demandes de
 * permission.
 */
class MainActivity : FlutterActivity() {
    private var hotspot: HotspotHandler? = null
    private var wifi: WifiHandler? = null
    private var device: DeviceHandler? = null
    private val permissions = PermissionRequests(this)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Les boutons du téléphone règlent le volume du jeu, même quand aucun
        // son n'est en train de sortir.
        volumeControlStream = AudioManager.STREAM_MUSIC
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        hotspot = HotspotHandler(this, messenger, permissions)
        wifi = WifiHandler(this, messenger)
        device = DeviceHandler(this, messenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        hotspot?.dispose()
        wifi?.dispose()
        device?.dispose()
        hotspot = null
        wifi = null
        device = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        this.permissions.onResult(requestCode, grantResults)
    }
}
