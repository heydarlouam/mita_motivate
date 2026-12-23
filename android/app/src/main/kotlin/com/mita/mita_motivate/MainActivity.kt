package com.mita.mita_motivate

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "mita_motivate/media_session"
        private const val BATTERY_CHANNEL = "mita_motivate/battery_optimization"
        private const val MAX_PENDING_MEDIA_EVENTS = 16
        private var mediaEvents: MethodChannel? = null
        private var pendingItemId: String? = null
        private var flutterHandlerReady = false
        private val pendingMediaEvents = ArrayDeque<Pair<String, Any?>>()

        fun dispatchMediaEvent(method: String, arguments: Any?) {
            val channel = mediaEvents
            if (channel == null || !flutterHandlerReady) {
                if (pendingMediaEvents.size >= MAX_PENDING_MEDIA_EVENTS) {
                    pendingMediaEvents.removeFirst()
                }
                pendingMediaEvents.addLast(method to arguments)
                return
            }
            channel.invokeMethod(method, arguments)
        }
    }

    private lateinit var mediaControlChannel: MethodChannel
    private lateinit var batteryChannel: MethodChannel

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        mediaControlChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        )
        mediaEvents = mediaControlChannel
        mediaControlChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args == null) {
                        result.error("invalid_args", "Missing media session data", null)
                    } else {
                        try {
                            NativeMediaPlaybackService.startOrUpdate(
                                applicationContext,
                                args["itemId"] as? String ?: "",
                                args["title"] as? String ?: "Mita Motivate",
                                args["isPlaying"] as? Boolean ?: false,
                                (args["positionMs"] as? Number)?.toLong() ?: 0L,
                                (args["durationMs"] as? Number)?.toLong() ?: 0L
                            )
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("media_service_start_failed", error.message, null)
                        }
                    }
                }
                "release" -> {
                    NativeMediaSession.release(applicationContext)
                    result.success(null)
                }
                "markHandlerReady" -> {
                    flutterHandlerReady = true
                    while (pendingMediaEvents.isNotEmpty()) {
                        val (method, arguments) = pendingMediaEvents.removeFirst()
                        mediaControlChannel.invokeMethod(method, arguments)
                    }
                    result.success(null)
                }
                "getPendingItem" -> {
                    result.success(pendingItemId)
                    pendingItemId = null
                }
                else -> result.notImplemented()
            }
        }
        batteryChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BATTERY_CHANNEL
        )
        batteryChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "isIgnoringBatteryOptimizations" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                        result.success(true)
                    } else {
                        val powerManager = getSystemService(POWER_SERVICE) as PowerManager
                        result.success(powerManager.isIgnoringBatteryOptimizations(packageName))
                    }
                }
                "requestIgnoreBatteryOptimizations" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
                        result.success(true)
                    } else {
                        try {
                            val request = Intent(
                                Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName")
                            )
                            startActivity(request)
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("battery_request_failed", error.message, null)
                        }
                    }
                }
                "openAppBatterySettings" -> {
                    try {
                        val batteryDetails = Intent(
                            "android.settings.VIEW_ADVANCED_POWER_USAGE_DETAIL",
                            Uri.parse("package:$packageName")
                        )
                        batteryDetails.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(batteryDetails)
                        result.success(null)
                    } catch (batterySettingsError: Exception) {
                        try {
                            val appDetails = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName")
                            )
                            appDetails.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(appDetails)
                            result.success(null)
                        } catch (appSettingsError: Exception) {
                            result.error("battery_settings_unavailable", appSettingsError.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        dispatchLaunchIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        dispatchLaunchIntent(intent)
    }

    private fun dispatchLaunchIntent(intent: Intent?) {
        val id = intent?.getStringExtra("mita_item_id") ?: return
        val channel = mediaEvents
        if (channel == null || !flutterHandlerReady) {
            pendingItemId = id
        } else {
            channel.invokeMethod("openItem", id)
        }
        intent.removeExtra("mita_item_id")
    }

    override fun onDestroy() {
        if (mediaEvents === mediaControlChannel) {
            mediaEvents = null
            flutterHandlerReady = false
        }
        super.onDestroy()
    }
}
