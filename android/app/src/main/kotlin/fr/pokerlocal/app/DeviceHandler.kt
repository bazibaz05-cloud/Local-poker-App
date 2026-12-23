package fr.pokerlocal.app

import android.app.Activity
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.AudioManager
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.WindowManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Canal `poker_local/device` : écran allumé, vibration et mode de sonnerie (C9).
 *
 * - `keepScreenOn(bool)` : FLAG_KEEP_SCREEN_ON sur la fenêtre.
 * - `vibrate(List<Int>)` : vibration, pause, vibration… en millisecondes.
 * - `ringerMode` → `normal`, `vibrate` ou `silent`.
 * - Événement `ringerModeChanged(mode)` à chaque changement.
 */
class DeviceHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "poker_local/device")
    private val audio = activity.applicationContext.getSystemService(AudioManager::class.java)
    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            channel.invokeMethod("ringerModeChanged", ringerMode())
        }
    }

    init {
        channel.setMethodCallHandler(this)
        val filter = IntentFilter(AudioManager.RINGER_MODE_CHANGED_ACTION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            activity.registerReceiver(receiver, filter)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "keepScreenOn" -> {
                val on = call.arguments as? Boolean ?: false
                activity.runOnUiThread {
                    if (on) {
                        activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
                result.success(null)
            }
            "vibrate" -> {
                val pattern = (call.arguments as? List<*>)?.mapNotNull { (it as? Number)?.toLong() }
                if (!pattern.isNullOrEmpty()) vibrate(pattern)
                result.success(null)
            }
            "ringerMode" -> result.success(ringerMode())
            else -> result.notImplemented()
        }
    }

    private fun vibrate(pattern: List<Long>) {
        val vibrator = activity.applicationContext.getSystemService(Vibrator::class.java) ?: return
        if (!vibrator.hasVibrator()) return
        // La forme d'onde commence par une attente.
        val timings = longArrayOf(0, *pattern.toLongArray())
        when {
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU -> vibrator.vibrate(
                VibrationEffect.createWaveform(timings, -1),
                VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA),
            )
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                vibrator.vibrate(VibrationEffect.createWaveform(timings, -1))
            else -> {
                @Suppress("DEPRECATION")
                vibrator.vibrate(timings, -1)
            }
        }
    }

    private fun ringerMode(): String = when (audio?.ringerMode) {
        AudioManager.RINGER_MODE_SILENT -> "silent"
        AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
        else -> "normal"
    }

    /** Arrête l'écoute et libère le canal. */
    fun dispose() {
        try {
            activity.unregisterReceiver(receiver)
        } catch (e: IllegalArgumentException) {
            // Déjà désinscrit.
        }
        channel.setMethodCallHandler(null)
    }
}
