package com.mita.mita_motivate

import android.Manifest
import android.app.AlarmManager
import android.content.Intent
import android.content.pm.PackageManager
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
        private const val NOTIFICATION_PERMISSION_REQUEST = 7301
        private const val NOTIFICATION_PERMISSION_DENIALS_KEY = "notification_permission_denials"
        private const val NOTIFICATION_PERMISSION_REQUESTED_KEY = "notification_permission_requested"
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
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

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
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT < 33) {
                        if (androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled()) {
                            result.success(true)
                        } else {
                            val opened = openNotificationSettingsSafely(null)
                            if (opened) result.success(false)
                            else result.error("notification_settings_unavailable", "Unable to open notification settings.", null)
                        }
                    } else if (
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                    ) {
                        getSharedPreferences("mita_permissions", MODE_PRIVATE).edit()
                            .putInt(NOTIFICATION_PERMISSION_DENIALS_KEY, 0)
                            .putBoolean(NOTIFICATION_PERMISSION_REQUESTED_KEY, false)
                            .apply()
                        if (androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled()) {
                            result.success(true)
                        } else {
                            val opened = openNotificationSettingsSafely(null)
                            if (opened) result.success(false)
                            else result.error("notification_settings_unavailable", "Unable to open notification settings.", null)
                        }
                    } else if (pendingNotificationPermissionResult != null) {
                        result.error("permission_request_in_progress", "A notification permission request is already active.", null)
                    } else if (isNotificationPermissionPermanentlyDenied()) {
                        val opened = openNotificationSettingsSafely(null)
                        if (opened) result.success(false)
                        else result.error("notification_settings_unavailable", "Unable to open notification settings.", null)
                    } else {
                        pendingNotificationPermissionResult = result
                        requestPermissions(
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            NOTIFICATION_PERMISSION_REQUEST
                        )
                    }
                }
                "shouldOpenNotificationSettings" -> {
                    val runtimePermissionGranted = Build.VERSION.SDK_INT < 33 ||
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                    val appNotificationsEnabled =
                        androidx.core.app.NotificationManagerCompat.from(this).areNotificationsEnabled()
                    result.success(
                        if (runtimePermissionGranted) !appNotificationsEnabled
                        else isNotificationPermissionPermanentlyDenied()
                    )
                }
                "canScheduleExactAlarms" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                        result.success(true)
                    } else {
                        val alarmManager = getSystemService(ALARM_SERVICE) as AlarmManager
                        result.success(alarmManager.canScheduleExactAlarms())
                    }
                }
                "requestExactAlarmPermission" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                        result.success(true)
                    } else {
                        try {
                            val request = Intent(
                                Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                Uri.parse("package:$packageName")
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(request)
                            result.success(false)
                        } catch (error: Exception) {
                            result.error("exact_alarm_settings_unavailable", error.message, null)
                        }
                    }
                }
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
                "openNotificationSettings" -> {
                    val channelId = call.argument<String>("channelId")
                    if (openNotificationSettingsSafely(channelId)) {
                        result.success(null)
                    } else {
                        result.error("notification_settings_unavailable", "Unable to open app settings.", null)
                    }
                }
                "openAppBatterySettings" -> {
                    try {
                        val batteryDetails = Intent(
                            "android.settings.VIEW_ADVANCED_POWER_USAGE_DETAIL",
                            Uri.parse("package:$packageName")
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(batteryDetails)
                        result.success(null)
                    } catch (batterySettingsError: Exception) {
                        try {
                            val batteryOptimizationSettings = Intent(
                                Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(batteryOptimizationSettings)
                            result.success(null)
                        } catch (optimizationSettingsError: Exception) {
                            try {
                                val appDetails = Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName")
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(appDetails)
                                result.success(null)
                            } catch (appSettingsError: Exception) {
                                result.error("battery_settings_unavailable", appSettingsError.message, null)
                            }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
        dispatchLaunchIntent(intent)
    }

    private fun isNotificationPermissionPermanentlyDenied(): Boolean {
        if (Build.VERSION.SDK_INT < 33 ||
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        ) return false

        val preferences = getSharedPreferences("mita_permissions", MODE_PRIVATE)
        val hasRequestedBefore = preferences.getBoolean(NOTIFICATION_PERMISSION_REQUESTED_KEY, false)
        // The rationale flag is meaningful only after this app has requested the permission.
        // This is the best public Android signal; Android does not expose USER_FIXED publicly.
        return hasRequestedBefore &&
            !shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)
    }

    private fun openNotificationSettingsSafely(channelId: String?): Boolean {
        val intents = mutableListOf<Intent>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !channelId.isNullOrBlank()) {
            intents += Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                putExtra(Settings.EXTRA_CHANNEL_ID, channelId)
            }
        }
        intents += Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
            putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            putExtra("app_package", packageName)
            putExtra("app_uid", applicationInfo.uid)
        }
        intents += Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:$packageName")
        )

        for (settingsIntent in intents) {
            try {
                settingsIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(settingsIntent)
                return true
            } catch (_: Exception) {
                // Try the next standard settings destination on OEM-customized Android.
            }
        }
        return false
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            if (Build.VERSION.SDK_INT >= 33) {
                val preferences = getSharedPreferences("mita_permissions", MODE_PRIVATE)
                if (granted) {
                    preferences.edit()
                        .putInt(NOTIFICATION_PERMISSION_DENIALS_KEY, 0)
                        .putBoolean(NOTIFICATION_PERMISSION_REQUESTED_KEY, false)
                        .apply()
                } else {
                    val currentDenials = preferences.getInt(NOTIFICATION_PERMISSION_DENIALS_KEY, 0)
                    preferences.edit()
                        .putInt(NOTIFICATION_PERMISSION_DENIALS_KEY, (currentDenials + 1).coerceAtMost(100))
                        .putBoolean(NOTIFICATION_PERMISSION_REQUESTED_KEY, true)
                        .apply()
                }
            }
            pendingNotificationPermissionResult?.success(granted)
            pendingNotificationPermissionResult = null
        }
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
