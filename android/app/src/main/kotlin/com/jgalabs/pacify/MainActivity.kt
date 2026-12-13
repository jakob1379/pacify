package com.jgalabs.pacify

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import androidx.core.app.NotificationCompat
import com.spotify.android.appremote.api.ConnectionParams
import com.spotify.android.appremote.api.Connector
import com.spotify.android.appremote.api.SpotifyAppRemote
import com.spotify.android.appremote.api.error.CouldNotFindSpotifyApp
import com.spotify.android.appremote.api.error.NotLoggedInException
import com.spotify.android.appremote.api.error.UserNotAuthorizedException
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

    private var spotifyAppRemote: SpotifyAppRemote? = null
    private var pendingConnection: MethodChannel.Result? = null
    private var connectionInProgress = false
    private var connectionGeneration = 0
    private var spotifyClientId: String? = null
    private var spotifyRedirectUri: String? = null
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
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.jgalabs.pacify/spotify",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasInternetConnection" -> result.success(hasInternetConnection())
                "connect" -> {
                    val clientId = call.argument<String>("clientId")
                    val redirectUri = call.argument<String>("redirectUri")
                    if (clientId.isNullOrBlank() || redirectUri.isNullOrBlank()) {
                        result.error(
                            "invalid_configuration",
                            "Spotify is not configured for this build.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    connectSpotify(
                        clientId,
                        redirectUri,
                        call.argument<Boolean>("showAuthView") ?: true,
                        result,
                    )
                }
                "disconnect" -> {
                    spotifyClientId = null
                    spotifyRedirectUri = null
                    connectionGeneration++
                    finishConnection { it.success(false) }
                    disconnectSpotify()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun connectSpotify(
        clientId: String,
        redirectUri: String,
        showAuthView: Boolean,
        result: MethodChannel.Result?,
    ) {
        if (spotifyAppRemote?.isConnected == true) {
            result?.success(true)
            return
        }
        if (!SpotifyAppRemote.isSpotifyInstalled(this)) {
            result?.success(false)
            return
        }
        if (showAuthView && !hasInternetConnection()) {
            result?.error(
                "spotify_offline",
                "Connect to the internet to sign in to Spotify.",
                null,
            )
            return
        }
        if (connectionInProgress) {
            result?.error(
                "connection_in_progress",
                "Spotify connection is already in progress.",
                null,
            )
            return
        }

        spotifyClientId = clientId
        spotifyRedirectUri = redirectUri
        val generation = ++connectionGeneration
        connectionInProgress = true
        pendingConnection = result
        val params =
            ConnectionParams.Builder(clientId)
                .setRedirectUri(redirectUri)
                .showAuthView(showAuthView)
                .build()
        try {
            SpotifyAppRemote.connect(
                this,
                params,
                object : Connector.ConnectionListener {
                    override fun onConnected(appRemote: SpotifyAppRemote) {
                        if (generation != connectionGeneration ||
                            !connectionInProgress
                        ) {
                            disconnectAppRemote(appRemote)
                            return
                        }
                        spotifyAppRemote = appRemote
                        finishConnection { it.success(true) }
                    }

                    override fun onFailure(error: Throwable) {
                        reportConnectionFailure(error, generation)
                    }
                },
            )
        } catch (error: RuntimeException) {
            reportConnectionFailure(error, generation)
        }
    }

    private fun hasInternetConnection(): Boolean {
        val connectivity = getSystemService(ConnectivityManager::class.java)
        val network = connectivity.activeNetwork ?: return false
        val capabilities = connectivity.getNetworkCapabilities(network) ?: return false
        return capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
    }

    private fun reportConnectionFailure(
        error: Throwable,
        generation: Int,
    ) {
        if (generation != connectionGeneration) return
        connectionInProgress = false
        if (error is CouldNotFindSpotifyApp ||
            error is NotLoggedInException
        ) {
            finishConnection { it.success(false) }
        } else if (error is UserNotAuthorizedException) {
            finishConnection {
                it.error(
                    "spotify_not_authorized",
                    "Authorize Pacify in Spotify to continue.",
                    null,
                )
            }
        } else {
            finishConnection {
                it.error(
                    "spotify_connection_failed",
                    "Pacify could not connect to the Spotify app. Please try again.",
                    error.javaClass.simpleName,
                )
            }
        }
    }

    private fun finishConnection(
        complete: (MethodChannel.Result) -> Unit,
    ) {
        connectionInProgress = false
        val result = pendingConnection ?: return
        pendingConnection = null
        complete(result)
    }

    override fun onStart() {
        super.onStart()
        val clientId = spotifyClientId
        val redirectUri = spotifyRedirectUri
        if (clientId != null &&
            redirectUri != null &&
            spotifyAppRemote?.isConnected != true &&
            !connectionInProgress
        ) {
            connectSpotify(clientId, redirectUri, false, null)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleTrackingIntent(intent)
    }

    override fun onStop() {
        if (!connectionInProgress) {
            disconnectSpotify()
        }
        super.onStop()
    }

    override fun onDestroy() {
        startTrackingHandlerReady = false
        trackingChannel?.setMethodCallHandler(null)
        trackingChannel = null
        spotifyClientId = null
        spotifyRedirectUri = null
        connectionGeneration++
        disconnectSpotify()
        finishConnection {
            it.error(
                "connection_cancelled",
                "Spotify connection was cancelled.",
                null,
            )
        }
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

    private fun disconnectSpotify() {
        val appRemote = spotifyAppRemote
        spotifyAppRemote = null
        if (appRemote != null) disconnectAppRemote(appRemote)
    }

    private fun disconnectAppRemote(appRemote: SpotifyAppRemote) {
        try {
            SpotifyAppRemote.disconnect(appRemote)
        } catch (_: RuntimeException) {
            // Teardown must not crash lifecycle callbacks or block logout.
        }
    }
}
