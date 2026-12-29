package com.jgalabs.pacify

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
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
    private var spotifyAppRemote: SpotifyAppRemote? = null
    private var pendingConnection: MethodChannel.Result? = null
    private var connectionInProgress = false
    private var connectionGeneration = 0

    // The tracking service keeps the process alive, so an engine that outlives this
    // activity keeps recording when Android or the user closes the screen.
    override fun provideFlutterEngine(context: Context): FlutterEngine =
        sharedEngine ?: FlutterEngine(context.applicationContext).also { sharedEngine = it }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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

    override fun onStop() {
        if (!connectionInProgress) {
            disconnectSpotify()
        }
        super.onStop()
    }

    override fun onDestroy() {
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

    private companion object {
        var sharedEngine: FlutterEngine? = null

        // The engine still considers Spotify connected, so the next activity must reconnect.
        var spotifyClientId: String? = null
        var spotifyRedirectUri: String? = null
    }
}
