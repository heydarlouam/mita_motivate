package com.mita.mita_motivate

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class MediaActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        when (intent?.action) {
            ACTION_TOGGLE -> NativeMediaSession.dispatchToggle()
            ACTION_SEEK -> NativeMediaSession.dispatchSeek(
                intent.getLongExtra(EXTRA_POSITION_MS, 0L)
            )
        }
    }

    companion object {
        const val ACTION_TOGGLE = "com.mita.mita_motivate.MEDIA_TOGGLE"
        const val ACTION_SEEK = "com.mita.mita_motivate.MEDIA_SEEK"
        const val EXTRA_POSITION_MS = "position_ms"
    }
}
