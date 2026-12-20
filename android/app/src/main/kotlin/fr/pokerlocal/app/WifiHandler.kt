package fr.pokerlocal.app

import android.app.Activity
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.wifi.WifiManager
import android.net.wifi.WifiNetworkSpecifier
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Canal `poker_local/wifi` : rejoindre le Wi-Fi de la table.
 *
 * - `connect(ssid, password, security)` : WifiNetworkSpecifier sans
 *   capacité internet ; le système affiche toujours sa confirmation (C4).
 *   La requête reste active pendant toute la partie, et le processus est
 *   lié au réseau pour que le trafic ne parte pas par les données mobiles.
 * - `bindToCurrentWifi` : repli manuel, lie le processus au Wi-Fi actuel.
 * - `release` : libère la requête et la liaison.
 * - Événement `lost` : le réseau de la table a été perdu.
 *
 * Codes d'erreur : WIFI_OFF, UNAVAILABLE (refusé, introuvable ou délai
 * dépassé : Android ne les distingue pas), GENERIC.
 */
class WifiHandler(
    activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "poker_local/wifi")
    private val main = Handler(Looper.getMainLooper())
    private val context = activity.applicationContext
    private val connectivity = context.getSystemService(ConnectivityManager::class.java)
    private val wifi = context.getSystemService(WifiManager::class.java)
    private var callback: ConnectivityManager.NetworkCallback? = null
    private var bound: Network? = null
    private var pending: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "connect" -> connect(
                ssid = call.argument<String>("ssid"),
                password = call.argument<String>("password"),
                security = call.argument<String>("security") ?: "wpa2",
                result = result,
            )
            "bindToCurrentWifi" -> result.success(bindToCurrentWifi())
            "release" -> {
                release()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun connect(ssid: String?, password: String?, security: String, result: MethodChannel.Result) {
        if (ssid.isNullOrEmpty()) {
            result.error("GENERIC", "Nom du Wi-Fi manquant.", null)
            return
        }
        if (!wifi.isWifiEnabled) {
            result.error("WIFI_OFF", "Wi-Fi désactivé.", null)
            return
        }
        release()
        val specifier = try {
            WifiNetworkSpecifier.Builder().setSsid(ssid).apply {
                if (!password.isNullOrEmpty()) {
                    when (security) {
                        "wpa3" -> setWpa3Passphrase(password)
                        // Le mode de transition accepte aussi WPA2.
                        else -> setWpa2Passphrase(password)
                    }
                }
            }.build()
        } catch (e: IllegalArgumentException) {
            result.error("GENERIC", e.message ?: "Wi-Fi invalide.", null)
            return
        }
        val request = NetworkRequest.Builder()
            .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
            .removeCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
            .setNetworkSpecifier(specifier)
            .build()
        pending = result
        val cb = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                main.post {
                    connectivity.bindProcessToNetwork(network)
                    bound = network
                    pending?.success(null)
                    pending = null
                }
            }

            override fun onUnavailable() {
                main.post {
                    callback = null
                    pending?.error("UNAVAILABLE", "Wi-Fi refusé ou introuvable.", null)
                    pending = null
                }
            }

            override fun onLost(network: Network) {
                main.post {
                    if (network == bound) {
                        connectivity.bindProcessToNetwork(null)
                        bound = null
                        channel.invokeMethod("lost", null)
                    }
                }
            }
        }
        callback = cb
        try {
            // Délai d'une minute : le temps de lire et d'accepter la demande.
            connectivity.requestNetwork(request, cb, 60_000)
        } catch (e: RuntimeException) {
            callback = null
            pending = null
            result.error("GENERIC", e.message ?: "Demande refusée.", null)
        }
    }

    /** Lie le processus au Wi-Fi actuel (connexion faite dans les réglages). */
    @Suppress("DEPRECATION")
    private fun bindToCurrentWifi(): Boolean {
        val network = connectivity.allNetworks.firstOrNull { net ->
            connectivity.getNetworkCapabilities(net)
                ?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) == true
        } ?: return false
        bound = network
        return connectivity.bindProcessToNetwork(network)
    }

    private fun release() {
        callback?.let {
            try {
                connectivity.unregisterNetworkCallback(it)
            } catch (e: IllegalArgumentException) {
                // Déjà libéré.
            }
        }
        callback = null
        if (bound != null) connectivity.bindProcessToNetwork(null)
        bound = null
        pending?.error("UNAVAILABLE", "Demande annulée.", null)
        pending = null
    }

    /** Libère le réseau et le canal. */
    fun dispose() {
        release()
        channel.setMethodCallHandler(null)
    }
}
