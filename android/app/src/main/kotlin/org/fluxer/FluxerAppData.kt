// FluxerPlayer: borrar los datos de la app (lo mismo que en los ajustes de
// Android). Android la cierra al acabar.

package org.fluxer

import android.app.ActivityManager
import android.app.Activity
import android.content.Context
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

object FluxerAppData {
    private const val CHANNEL = "fluxer/app_data"

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "clearData" -> {
                    val manager = activity.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
                    result.success(manager?.clearApplicationUserData() == true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
