package fr.pokerlocal.app

import android.Manifest
import android.app.Activity
import android.location.LocationManager
import android.net.wifi.SoftApConfiguration
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.net.Inet4Address
import java.net.NetworkInterface

/**
 * Canal `poker_local/hotspot` : point d'accès local (LocalOnlyHotspot).
 *
 * - `start` → `{ssid, password, security, ip}` ; le système choisit le
 *   nom, le mot de passe et la sécurité (contrainte C3).
 * - `stop` ; événement `stopped` si le système arrête le point d'accès.
 *
 * Codes d'erreur : PERMISSION_DENIED, LOCATION_DISABLED, INCOMPATIBLE_MODE,
 * NO_CHANNEL, NO_IP, GENERIC (messages en français côté Dart).
 */
class HotspotHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
    private val permissions: PermissionRequests,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "poker_local/hotspot")
    private val main = Handler(Looper.getMainLooper())
    private val wifi = activity.applicationContext.getSystemService(WifiManager::class.java)
    private var reservation: WifiManager.LocalOnlyHotspotReservation? = null
    private var info: Map<String, String>? = null
    private var pending: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> start(result)
            "stop" -> {
                stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** Permission exigée par LocalOnlyHotspot selon la version d'Android. */
    private fun requiredPermission(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.NEARBY_WIFI_DEVICES
        } else {
            Manifest.permission.ACCESS_FINE_LOCATION
        }

    private fun start(result: MethodChannel.Result) {
        info?.let {
            // Déjà démarré : mêmes identifiants.
            result.success(it)
            return
        }
        if (pending != null) {
            result.error("GENERIC", "Démarrage déjà en cours.", null)
            return
        }
        pending = result
        permissions.request(arrayOf(requiredPermission())) { granted ->
            if (!granted) {
                fail("PERMISSION_DENIED", "Permission refusée.")
            } else if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU && !locationEnabled()) {
                // Android 10 à 12 : la localisation doit être activée.
                fail("LOCATION_DISABLED", "Localisation désactivée.")
            } else {
                startHotspot()
            }
        }
    }

    private fun locationEnabled(): Boolean {
        val location = activity.getSystemService(LocationManager::class.java)
        return location?.isLocationEnabled ?: false
    }

    private fun startHotspot() {
        try {
            wifi.startLocalOnlyHotspot(
                object : WifiManager.LocalOnlyHotspotCallback() {
                    override fun onStarted(res: WifiManager.LocalOnlyHotspotReservation) {
                        reservation = res
                        val credentials = credentialsOf(res)
                        if (credentials == null) {
                            res.close()
                            reservation = null
                            fail("GENERIC", "Identifiants du point d'accès illisibles.")
                            return
                        }
                        // L'adresse IP n'est pas toujours attribuée tout de suite.
                        Thread {
                            val ip = waitForHotspotIp()
                            main.post { onAddress(credentials, ip) }
                        }.start()
                    }

                    override fun onStopped() {
                        reservation = null
                        info = null
                        channel.invokeMethod("stopped", null)
                    }

                    override fun onFailed(reason: Int) {
                        reservation = null
                        val code = when (reason) {
                            ERROR_NO_CHANNEL -> "NO_CHANNEL"
                            ERROR_INCOMPATIBLE_MODE -> "INCOMPATIBLE_MODE"
                            else -> "GENERIC"
                        }
                        fail(code, "Échec du point d'accès ($reason).")
                    }
                },
                main,
            )
        } catch (e: SecurityException) {
            fail("PERMISSION_DENIED", e.message ?: "Permission refusée.")
        } catch (e: IllegalStateException) {
            // Une demande est déjà en cours côté système.
            fail("INCOMPATIBLE_MODE", e.message ?: "Mode incompatible.")
        }
    }

    private fun onAddress(credentials: Map<String, String>, ip: String?) {
        if (reservation == null) {
            fail("GENERIC", "Point d'accès arrêté.")
            return
        }
        if (ip == null) {
            stop()
            fail("NO_IP", "Adresse IP du point d'accès introuvable.")
            return
        }
        val full = credentials + ("ip" to ip)
        info = full
        pending?.success(full)
        pending = null
    }

    /** SSID, mot de passe et sécurité du point d'accès. */
    @Suppress("DEPRECATION")
    private fun credentialsOf(res: WifiManager.LocalOnlyHotspotReservation): Map<String, String>? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val config = res.softApConfiguration
            val ssid = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                config.wifiSsid?.toString()?.removeSurrounding("\"")
            } else {
                config.ssid
            } ?: return null
            val security = when (config.securityType) {
                SoftApConfiguration.SECURITY_TYPE_WPA3_SAE -> "wpa3"
                SoftApConfiguration.SECURITY_TYPE_WPA3_SAE_TRANSITION -> "wpa3t"
                else -> "wpa2"
            }
            return mapOf(
                "ssid" to ssid,
                "password" to (config.passphrase ?: ""),
                "security" to security,
            )
        }
        // Android 10 : ancienne WifiConfiguration, toujours en WPA2.
        val config = res.wifiConfiguration ?: return null
        val ssid = config.SSID?.removeSurrounding("\"") ?: return null
        return mapOf(
            "ssid" to ssid,
            "password" to (config.preSharedKey?.removeSurrounding("\"") ?: ""),
            "security" to "wpa2",
        )
    }

    /**
     * Cherche l'adresse IPv4 du point d'accès pendant 5 s au plus. `wlan0`
     * n'est accepté qu'après 3 s : c'est d'habitude le Wi-Fi client, sauf
     * sur les appareils qui ne savent pas faire les deux à la fois.
     */
    private fun waitForHotspotIp(): String? {
        for (attempt in 0 until 25) {
            hotspotIp(allowClientInterface = attempt >= 15)?.let { return it }
            Thread.sleep(200)
        }
        return null
    }

    /**
     * Adresse IPv4 privée de l'interface du point d'accès : `ap0`, `swlan0`,
     * `softap0`, `wlan1`… selon les constructeurs ; `wlan0` seulement si
     * [allowClientInterface]. Jamais les interfaces de données mobiles.
     */
    private fun hotspotIp(allowClientInterface: Boolean): String? {
        val candidates = mutableListOf<Pair<String, String>>()
        val interfaces = try {
            NetworkInterface.getNetworkInterfaces()?.toList() ?: emptyList()
        } catch (e: Exception) {
            emptyList()
        }
        for (nif in interfaces) {
            val up = try {
                nif.isUp && !nif.isLoopback
            } catch (e: Exception) {
                false
            }
            if (!up) continue
            for (address in nif.inetAddresses.toList()) {
                if (address is Inet4Address && address.isSiteLocalAddress) {
                    candidates += nif.name to (address.hostAddress ?: continue)
                }
            }
        }
        fun rank(name: String): Int = when {
            name.startsWith("ap") || name.startsWith("swlan") || name.startsWith("softap") -> 0
            name.startsWith("wlan") && name != "wlan0" -> 1
            name.startsWith("wigig") -> 2
            name.startsWith("rmnet") || name.startsWith("ccmni") || name.startsWith("v4-") -> 9
            name == "wlan0" -> 8
            else -> 5
        }
        val limit = if (allowClientInterface) 9 else 8
        return candidates
            .filter { rank(it.first) < limit }
            .minByOrNull { rank(it.first) }
            ?.second
    }

    private fun fail(code: String, message: String) {
        pending?.error(code, message, null)
        pending = null
    }

    private fun stop() {
        reservation?.close()
        reservation = null
        info = null
    }

    /** Libère le point d'accès et le canal. */
    fun dispose() {
        stop()
        channel.setMethodCallHandler(null)
    }
}
