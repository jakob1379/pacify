package com.jgalabs.pacify

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val TRACKING_CHANNEL = "com.jgalabs.pacify/tracking"
        private const val TRACKING_NOTIFICATION_CHANNEL = "notification_channel_id"
        private const val TRACKING_NOTIFICATION_ID = 1000
        private const val TRACKING_ACTION = "trackingAction"
        private const val START_TRACKING = "start"
    }

    private var trackingChannel: MethodChannel? = null
    private var startTrackingHandlerReady = false
    private var startTrackingPending = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        trackingChannel =
            MethodChannel(
                flutterEngine.dartExecutor.binaryMessenger,
                TRACKING_CHANNEL,
            ).also { channel ->
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "showStoppedNotification" -> {
                            showStoppedTrackingNotification()
                            result.success(null)
                        }
                        "clearStoppedNotification" -> {
                            clearStoppedTrackingNotification()
                            result.success(null)
                        }
                        "startTrackingHandlerReady" -> {
                            startTrackingHandlerReady = true
                            result.success(null)
                            deliverPendingStartTracking()
                        }
                        "startTrackingHandlerCleared" -> {
                            startTrackingHandlerReady = false
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }
            }
        handleTrackingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleTrackingIntent(intent)
    }

    override fun onDestroy() {
        startTrackingHandlerReady = false
        trackingChannel?.setMethodCallHandler(null)
        trackingChannel = null
        super.onDestroy()
    }

    private fun showStoppedTrackingNotification() {
        val notificationManager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            notificationManager.getNotificationChannel(TRACKING_NOTIFICATION_CHANNEL) == null
        ) {
            notificationManager.createNotificationChannel(
                NotificationChannel(
                    TRACKING_NOTIFICATION_CHANNEL,
                    "Pace tracking",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "Shows whether Pacify is tracking your pace."
                    setSound(null, null)
                    enableVibration(false)
                },
            )
        }

        val launchIntent =
            packageManager.getLaunchIntentForPackage(packageName)?.apply {
                addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                putExtra(TRACKING_ACTION, START_TRACKING)
            } ?: return
        val pendingIntent =
            PendingIntent.getActivity(
                this,
                TRACKING_NOTIFICATION_ID,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        val notification =
            NotificationCompat.Builder(this, TRACKING_NOTIFICATION_CHANNEL)
                .setSmallIcon(applicationInfo.icon)
                .setContentTitle("Pace tracking stopped")
                .setContentText("Tap to start pace tracking")
                .setContentIntent(pendingIntent)
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setOnlyAlertOnce(true)
                .setAutoCancel(true)
                .setOngoing(false)
                .build()

        notificationManager.notify(TRACKING_NOTIFICATION_ID, notification)
    }

    private fun clearStoppedTrackingNotification() {
        getSystemService(NotificationManager::class.java)
            .cancel(TRACKING_NOTIFICATION_ID)
    }

    private fun handleTrackingIntent(intent: Intent) {
        if (intent.getStringExtra(TRACKING_ACTION) != START_TRACKING) return

        intent.removeExtra(TRACKING_ACTION)
        startTrackingPending = true
        deliverPendingStartTracking()
    }

    private fun deliverPendingStartTracking() {
        val channel = trackingChannel ?: return
        if (!startTrackingHandlerReady || !startTrackingPending) return

        startTrackingPending = false
        channel.invokeMethod(
            "startTracking",
            null,
            object : MethodChannel.Result {
                override fun success(result: Any?) = Unit

                override fun error(
                    errorCode: String,
                    errorMessage: String?,
                    errorDetails: Any?,
                ) {
                    retainStartTracking()
                }

                override fun notImplemented() {
                    retainStartTracking()
                }
            },
        )
    }

    private fun retainStartTracking() {
        startTrackingHandlerReady = false
        startTrackingPending = true
    }
}
