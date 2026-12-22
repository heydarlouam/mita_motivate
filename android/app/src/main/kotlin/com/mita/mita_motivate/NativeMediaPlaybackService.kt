package com.mita.mita_motivate

import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Keeps the audio playback session represented by an Android media-playback
 * foreground service while the Flutter media_kit player is active.
 *
 * The actual player remains the single media_kit Player owned by Flutter.
 */
class NativeMediaPlaybackService : Service() {
    private var foregroundStarted = false

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            stopPlaybackService()
            return START_NOT_STICKY
        }

        val itemId = intent?.getStringExtra(EXTRA_ITEM_ID)
        if (itemId.isNullOrEmpty()) {
            stopPlaybackService()
            return START_NOT_STICKY
        }

        val notification = NativeMediaSession.update(
            this,
            itemId,
            intent.getStringExtra(EXTRA_TITLE) ?: "Mita Motivate",
            intent.getBooleanExtra(EXTRA_IS_PLAYING, false),
            intent.getLongExtra(EXTRA_POSITION_MS, 0L),
            intent.getLongExtra(EXTRA_DURATION_MS, 0L)
        )

        if (!foregroundStarted) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NativeMediaSession.NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                )
            } else {
                startForeground(NativeMediaSession.NOTIFICATION_ID, notification)
            }
            foregroundStarted = true
        } else {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NativeMediaSession.NOTIFICATION_ID, notification)
        }

        return START_NOT_STICKY
    }

    private fun stopPlaybackService() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        NativeMediaSession.releaseSession(this)
        stopSelf()
    }

    override fun onDestroy() {
        if (foregroundStarted) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                stopForeground(STOP_FOREGROUND_REMOVE)
            } else {
                @Suppress("DEPRECATION")
                stopForeground(true)
            }
        }
        NativeMediaSession.releaseSession(this)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val ACTION_UPDATE = "com.mita.mita_motivate.MEDIA_UPDATE"
        private const val ACTION_STOP = "com.mita.mita_motivate.MEDIA_STOP"
        private const val EXTRA_ITEM_ID = "item_id"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_IS_PLAYING = "is_playing"
        private const val EXTRA_POSITION_MS = "position_ms"
        private const val EXTRA_DURATION_MS = "duration_ms"

        fun startOrUpdate(
            context: Context,
            itemId: String,
            title: String,
            isPlaying: Boolean,
            positionMs: Long,
            durationMs: Long
        ) {
            val app = context.applicationContext
            val intent = Intent(app, NativeMediaPlaybackService::class.java).apply {
                action = ACTION_UPDATE
                putExtra(EXTRA_ITEM_ID, itemId)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_IS_PLAYING, isPlaying)
                putExtra(EXTRA_POSITION_MS, positionMs)
                putExtra(EXTRA_DURATION_MS, durationMs)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                app.startForegroundService(intent)
            } else {
                app.startService(intent)
            }
        }
    }
}
