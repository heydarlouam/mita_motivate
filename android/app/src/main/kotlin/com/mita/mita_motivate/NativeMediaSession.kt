package com.mita.mita_motivate

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build

object NativeMediaSession {
    private const val CHANNEL_ID = "mita_now_playing"
    private const val NOTIFICATION_ID = 0x4D495441
    private var session: MediaSession? = null
    private var itemId: String = ""
    private var title: String = "Mita Motivate"
    private var playing = false

    fun update(
        context: Context,
        newItemId: String,
        newTitle: String,
        isPlaying: Boolean,
        positionMs: Long,
        durationMs: Long
    ) {
        val app = context.applicationContext
        itemId = newItemId
        title = newTitle
        playing = isPlaying
        ensureChannel(app)

        val mediaSession = ensureSession(app)
        mediaSession.setMetadata(
            MediaMetadata.Builder()
                .putString(MediaMetadata.METADATA_KEY_TITLE, title)
                .putString(MediaMetadata.METADATA_KEY_ARTIST, "Mita Motivate")
                .putLong(MediaMetadata.METADATA_KEY_DURATION, durationMs.coerceAtLeast(0L))
                .build()
        )
        val actions = PlaybackState.ACTION_PLAY or
            PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SEEK_TO or
            PlaybackState.ACTION_STOP
        mediaSession.setPlaybackState(
            PlaybackState.Builder()
                .setActions(actions)
                .setState(
                    if (playing) PlaybackState.STATE_PLAYING
                    else PlaybackState.STATE_PAUSED,
                    positionMs.coerceAtLeast(0L),
                    if (playing) 1.0f else 0.0f
                )
                .build()
        )
        mediaSession.isActive = true

        val launchIntent = app.packageManager.getLaunchIntentForPackage(app.packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra("mita_item_id", itemId)
        }
        val contentIntent = launchIntent?.let {
            PendingIntent.getActivity(
                app, 11, it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
        val toggleIntent = PendingIntent.getBroadcast(
            app,
            10,
            Intent(app, MediaActionReceiver::class.java)
                .setAction(MediaActionReceiver.ACTION_TOGGLE),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(app, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(app)
        }
        val notification = builder
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(title)
            .setContentText("Mita Motivate")
            .setContentIntent(contentIntent)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setCategory(Notification.CATEGORY_TRANSPORT)
            .setOngoing(playing)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .addAction(
                Notification.Action.Builder(
                    if (playing) android.R.drawable.ic_media_pause
                    else android.R.drawable.ic_media_play,
                    if (playing) "Pause" else "Play",
                    toggleIntent
                ).build()
            )
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(mediaSession.sessionToken)
                    .setShowActionsInCompactView(0)
            )
            .build()

        try {
            val manager = app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, notification)
        } catch (_: SecurityException) {
            // Notifications may be disabled by the user on Android 13+.
        }
    }

    fun release(context: Context) {
        val manager = context.applicationContext
            .getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.cancel(NOTIFICATION_ID)
        session?.isActive = false
        session?.release()
        session = null
        itemId = ""
        playing = false
    }

    fun dispatchToggle() {
        MainActivity.dispatchMediaEvent("togglePlayback", null)
    }

    fun dispatchSeek(positionMs: Long) {
        MainActivity.dispatchMediaEvent("seekTo", positionMs)
    }

    private fun ensureSession(context: Context): MediaSession {
        session?.let { return it }
        return MediaSession(context, "MitaMotivateMediaSession").also { created ->
            created.setCallback(object : MediaSession.Callback() {
                override fun onPlay() = dispatchToggle()
                override fun onPause() = dispatchToggle()
                override fun onPlayFromMediaId(mediaId: String?, extras: android.os.Bundle?) =
                    dispatchToggle()
                override fun onSeekTo(pos: Long) = dispatchSeek(pos)
                override fun onStop() = dispatchToggle()
            })
            created.setFlags(
                MediaSession.FLAG_HANDLES_MEDIA_BUTTONS or
                    MediaSession.FLAG_HANDLES_TRANSPORT_CONTROLS
            )
            session = created
        }
    }

    private fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Audio playback",
                    NotificationManager.IMPORTANCE_LOW
                ).apply { description = "Current audio playback controls" }
            )
        }
    }
}
