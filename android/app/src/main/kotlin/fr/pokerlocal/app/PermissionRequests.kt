package fr.pokerlocal.app

import android.app.Activity
import android.content.pm.PackageManager

/**
 * Demandes de permission à l'exécution, sans dépendance à androidx :
 * chaque demande reçoit un code et son rappel est appelé avec le résultat.
 */
class PermissionRequests(private val activity: Activity) {
    private val pending = mutableMapOf<Int, (Boolean) -> Unit>()
    private var nextCode = 4100

    /** Vrai si toutes les [permissions] sont accordées. */
    fun granted(vararg permissions: String): Boolean = permissions.all {
        activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
    }

    /** Demande les [permissions] si besoin, puis appelle [done]. */
    fun request(permissions: Array<String>, done: (Boolean) -> Unit) {
        if (granted(*permissions)) {
            done(true)
            return
        }
        val code = nextCode++
        pending[code] = done
        activity.requestPermissions(permissions, code)
    }

    /** Résultat transmis par l'activité. */
    fun onResult(requestCode: Int, grantResults: IntArray) {
        val done = pending.remove(requestCode) ?: return
        done(
            grantResults.isNotEmpty() &&
                grantResults.all { it == PackageManager.PERMISSION_GRANTED },
        )
    }
}
