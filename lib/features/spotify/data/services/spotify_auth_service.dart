import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:url_launcher/url_launcher.dart';

class SpotifyAuthException implements Exception {
  const SpotifyAuthException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SpotifyAppNotAuthorizedException extends SpotifyAuthException {
  const SpotifyAppNotAuthorizedException()
      : super('Authorize Pacify in Spotify to continue.');
}

class SpotifyTokenStore {
  const SpotifyTokenStore([
    this._storage = const FlutterSecureStorage(),
  ]);

  final FlutterSecureStorage _storage;

  Future<String?> read(String key) => _storage.read(key: key);

  Future<void> write(String key, String value) {
    return _storage.write(key: key, value: value);
  }

  Future<void> delete(String key) => _storage.delete(key: key);
}

abstract interface class SpotifyConnection {
  Future<bool> hasConnection();
  Future<void> connect();
  Future<void> disconnect();
}

typedef SpotifyAppConnector = Future<bool> Function(
  String clientId,
  String redirectUri,
  bool showAuthView,
);

class SpotifyAuthService implements SpotifyConnection {
  SpotifyAuthService({
    Dio? dio,
    SpotifyTokenStore? tokenStore,
    Future<bool> Function(Uri)? launchBrowser,
    SpotifyAppConnector? connectToSpotifyApp,
    Future<void> Function()? disconnectFromSpotifyApp,
    Future<bool> Function()? checkInternetConnection,
    Future<void> Function()? waitUntilForeground,
    String clientId = defaultClientId,
    this.authorizationTimeout = const Duration(minutes: 5),
    this.nativeConnectionTimeout = const Duration(seconds: 15),
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 20),
                sendTimeout: const Duration(seconds: 15),
              ),
            ),
        _tokenStore = tokenStore ?? const SpotifyTokenStore(),
        _launchBrowser = launchBrowser ?? _launchExternally,
        _connectToSpotifyApp = connectToSpotifyApp ?? _connectNatively,
        _disconnectFromSpotifyApp =
            disconnectFromSpotifyApp ?? _disconnectNatively,
        _checkInternetConnection =
            checkInternetConnection ?? hasInternetConnection,
        _waitUntilForeground = waitUntilForeground ?? _waitUntilResumed,
        _clientId = clientId;

  // OAuth client IDs identify public clients and are not secrets. Local debug
  // and release-mode builds use this development app unless explicitly
  // overridden through SPOTIFY_CLIENT_ID.
  static const defaultClientId = String.fromEnvironment(
    'SPOTIFY_CLIENT_ID',
    defaultValue: 'fad728dcf71f49b0a49d0dc73a5ff2b9',
  );

  static const _accessTokenKey = 'spotify.access_token';
  static const _refreshTokenKey = 'spotify.refresh_token';
  static const _expiresAtKey = 'spotify.expires_at';
  static const _appRemoteAuthorizationKey = 'spotify.app_remote';
  static const _redirectPort = 8888;
  static const _appRemoteRedirectUri =
      'http://127.0.0.1:$_redirectPort/callback';
  static const _tokenEndpoint = 'https://accounts.spotify.com/api/token';
  static const _appRemoteChannel = MethodChannel(
    'com.jgalabs.pacify/spotify',
  );
  static const _scopes = [
    'user-read-playback-state',
    'user-modify-playback-state',
  ];

  final Dio _dio;
  final SpotifyTokenStore _tokenStore;
  final Future<bool> Function(Uri) _launchBrowser;
  final SpotifyAppConnector _connectToSpotifyApp;
  final Future<void> Function() _disconnectFromSpotifyApp;
  final Future<bool> Function() _checkInternetConnection;
  final Future<void> Function() _waitUntilForeground;
  final String _clientId;
  final Duration authorizationTimeout;
  final Duration nativeConnectionTimeout;
  final Random _random = Random.secure();
  Future<void>? _connectInFlight;
  Future<bool>? _restoreInFlight;
  Future<String>? _refreshInFlight;
  final Set<Future<void>> _connectionWritesInFlight = {};
  HttpServer? _callbackServer;
  int _connectionVersion = 0;

  @override
  Future<bool> hasConnection() {
    final inFlight = _restoreInFlight;
    if (inFlight != null) return inFlight;

    final connectionVersion = _connectionVersion;
    late final Future<bool> operation;
    operation = _restoreConnection(connectionVersion).whenComplete(() {
      if (identical(_restoreInFlight, operation)) _restoreInFlight = null;
    });
    _restoreInFlight = operation;
    return operation;
  }

  Future<bool> _restoreConnection(int connectionVersion) async {
    if (await _tokenStore.read(_appRemoteAuthorizationKey) == 'true') {
      if (connectionVersion != _connectionVersion) return false;
      try {
        final connected = await _connectToNative(showAuthView: false);
        if (connectionVersion != _connectionVersion) return false;
        if (connected) return true;
      } on SpotifyAppNotAuthorizedException {
        if (connectionVersion == _connectionVersion) {
          await _tokenStore.delete(_appRemoteAuthorizationKey);
        }
      } on SpotifyAuthException {
        // Keep the authorization marker after a transient native failure.
        // If offline, allow a previously authorized user to enter the app
        // instead of locking them out behind a disabled connect button.
        if (connectionVersion == _connectionVersion) {
          final isOnline = await _checkInternetConnection();
          if (connectionVersion != _connectionVersion) return false;
          if (!isOnline) return true;
        }
      }
    }
    if (connectionVersion != _connectionVersion) return false;
    final connected = await hasWebApiConnection();
    return connectionVersion == _connectionVersion && connected;
  }

  Future<bool> hasWebApiConnection() async {
    final refreshToken = await _tokenStore.read(_refreshTokenKey);
    return refreshToken?.trim().isNotEmpty ?? false;
  }

  @override
  Future<void> connect() {
    final inFlight = _connectInFlight;
    if (inFlight != null) return inFlight;

    final connectionVersion = ++_connectionVersion;
    late final Future<void> operation;
    operation = _performConnect(connectionVersion).whenComplete(() {
      if (identical(_connectInFlight, operation)) _connectInFlight = null;
    });
    _connectInFlight = operation;
    return operation;
  }

  @override
  Future<void> disconnect() async {
    _connectionVersion++;
    _connectInFlight = null;
    _refreshInFlight = null;
    final callbackServer = _callbackServer;
    _callbackServer = null;
    try {
      if (callbackServer != null) {
        try {
          await callbackServer.close(force: true);
        } catch (_) {
          // The server may already be closing after a completed callback.
        }
      }
      final pendingWrites = _connectionWritesInFlight.toList();
      for (final pendingWrite in pendingWrites) {
        try {
          await pendingWrite;
        } catch (_) {
          // Clearing the connection remains the final source of truth.
        }
      }
      await _clearConnection();
    } finally {
      await _disconnectNativeBestEffort();
    }
  }

  Future<void> _performConnect(int connectionVersion) async {
    if (_clientId.trim().isEmpty) {
      throw const SpotifyAuthException(
        'Spotify is not configured for this build.',
      );
    }

    HttpServer? callbackServer;
    try {
      var nativeConnected = false;
      try {
        nativeConnected = await _connectToNative(showAuthView: true);
      } on SpotifyAppNotAuthorizedException {
        // The explicit flow can continue with browser-based authorization.
      }
      if (nativeConnected) {
        // App Remote is the primary Android session. PKCE is the documented
        // fallback for devices where the Spotify app connection is unavailable.
        try {
          await _storeConnection(
            connectionVersion,
            () => _tokenStore.write(_appRemoteAuthorizationKey, 'true'),
          );
        } catch (_) {
          await _clearConnectionBestEffort();
          await _disconnectNativeBestEffort();
          rethrow;
        }
        return;
      }
      if (connectionVersion != _connectionVersion) {
        throw const SpotifyAuthException('Spotify connection was cancelled.');
      }

      try {
        callbackServer = await HttpServer.bind(
          InternetAddress.loopbackIPv4,
          _redirectPort,
        );
      } on SocketException {
        throw const SpotifyAuthException(
          'Spotify sign-in port is unavailable. Close other apps using '
          'port 8888 and try again.',
        );
      }
      if (connectionVersion != _connectionVersion) {
        throw const SpotifyAuthException('Spotify connection was cancelled.');
      }
      _callbackServer = callbackServer;
      final redirectUri = Uri.parse(
        'http://127.0.0.1:${callbackServer.port}/callback',
      );
      final verifier = _randomUrlSafe(64);
      final challenge = base64Url
          .encode(sha256.convert(utf8.encode(verifier)).bytes)
          .replaceAll('=', '');
      final state = _randomUrlSafe(32);
      final authorizationUri = Uri.https(
        'accounts.spotify.com',
        '/authorize',
        {
          'client_id': _clientId,
          'response_type': 'code',
          'redirect_uri': redirectUri.toString(),
          'scope': _scopes.join(' '),
          'code_challenge_method': 'S256',
          'code_challenge': challenge,
          'state': state,
        },
      );

      if (!await _launchBrowser(authorizationUri)) {
        throw const SpotifyAuthException(
          'Pacify could not open Spotify sign-in.',
        );
      }

      final callback = await callbackServer
          .asyncMap<HttpRequest?>((request) async {
            if (request.uri.path == '/callback') return request;
            request.response.statusCode = HttpStatus.notFound;
            await request.response.close();
            return null;
          })
          .firstWhere((request) => request != null)
          .then((request) => request!)
          .timeout(authorizationTimeout);
      final parameters = callback.uri.queryParameters;
      final isExpectedCallback =
          callback.uri.path == '/callback' && parameters['state'] == state;
      final code = parameters['code'];
      final denied = parameters['error'] != null;

      if (!isExpectedCallback) {
        await _replyToBrowser(callback.response, success: false);
        throw const SpotifyAuthException(
          'Spotify sign-in could not be verified. Please try again.',
        );
      }
      if (denied) {
        await _replyToBrowser(callback.response, success: false);
        throw const SpotifyAuthException(
          'Spotify connection was cancelled.',
        );
      }
      if (code == null || code.isEmpty) {
        await _replyToBrowser(callback.response, success: false);
        throw const SpotifyAuthException(
          'Spotify did not return an authorization code.',
        );
      }

      await _replyToBrowser(callback.response, success: true);
      // Android 15+ blocks network access while the browser covers the app.
      await _waitUntilForeground().timeout(authorizationTimeout);
      if (connectionVersion != _connectionVersion) {
        throw const SpotifyAuthException('Spotify connection was cancelled.');
      }
      final tokenResponse = await _dio.post<Map<String, dynamic>>(
        _tokenEndpoint,
        data: {
          'client_id': _clientId,
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': redirectUri.toString(),
          'code_verifier': verifier,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      await _storeInitialTokens(tokenResponse.data, connectionVersion);
    } on TimeoutException {
      throw const SpotifyAuthException(
        'Spotify sign-in timed out. Please try again.',
      );
    } on DioException catch (error) {
      throw SpotifyAuthException(_messageFrom(error));
    } on SpotifyAuthException {
      rethrow;
    } catch (error, stackTrace) {
      if (connectionVersion != _connectionVersion) {
        throw const SpotifyAuthException('Spotify connection was cancelled.');
      }
      developer.log(
        'Unexpected Spotify connection failure.',
        name: 'pacify.spotify',
        error: error,
        stackTrace: stackTrace,
      );
      throw const SpotifyAuthException(
        'Pacify could not connect to Spotify. Please try again.',
      );
    } finally {
      if (callbackServer != null) {
        await callbackServer.close(force: true);
        if (identical(_callbackServer, callbackServer)) {
          _callbackServer = null;
        }
      }
    }
  }

  Future<bool> _connectToNative({required bool showAuthView}) async {
    var timedOut = false;
    final timeout =
        showAuthView ? authorizationTimeout : nativeConnectionTimeout;
    final connected = await _connectToSpotifyApp(
      _clientId,
      _appRemoteRedirectUri,
      showAuthView,
    ).timeout(
      timeout,
      onTimeout: () {
        timedOut = true;
        return false;
      },
    );
    if (timedOut) {
      // Android disconnect invalidates its connection generation before
      // returning, so a late SDK callback can only tear down its stale remote.
      await _disconnectNativeBestEffort();
    }
    return connected;
  }

  Future<void> _disconnectNativeBestEffort() async {
    try {
      await _disconnectFromSpotifyApp();
    } on PlatformException {
      // Native teardown must not block browser fallback or local logout.
    }
  }

  Future<String> getWebApiAccessToken() async {
    final connectionVersion = _connectionVersion;
    final inFlight = _refreshInFlight;
    if (inFlight != null) return inFlight;

    final accessToken = await _tokenStore.read(_accessTokenKey);
    final expiresAt = int.tryParse(
      await _tokenStore.read(_expiresAtKey) ?? '',
    );
    final now = DateTime.now().millisecondsSinceEpoch;

    if (accessToken != null &&
        accessToken.isNotEmpty &&
        expiresAt != null &&
        expiresAt > now + const Duration(seconds: 30).inMilliseconds) {
      if (connectionVersion != _connectionVersion) {
        throw const SpotifyAuthException('Connect Spotify to continue.');
      }
      return accessToken;
    }

    final refreshToken = await _tokenStore.read(_refreshTokenKey);
    if (refreshToken == null || refreshToken.isEmpty) {
      throw const SpotifyAuthException('Connect Spotify to continue.');
    }

    final pendingRefresh = _refreshInFlight;
    if (pendingRefresh != null) return pendingRefresh;

    late final Future<String> operation;
    operation = _refresh(refreshToken, connectionVersion).whenComplete(() {
      if (identical(_refreshInFlight, operation)) _refreshInFlight = null;
    });
    _refreshInFlight = operation;
    return operation;
  }

  Future<String> _refresh(
    String refreshToken,
    int connectionVersion,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        _tokenEndpoint,
        data: {
          'client_id': _clientId,
          'grant_type': 'refresh_token',
          'refresh_token': refreshToken,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
      return _storeRefreshedTokens(
        response.data,
        refreshToken,
        connectionVersion,
      );
    } on DioException catch (error) {
      if (_isInvalidGrant(error) && connectionVersion == _connectionVersion) {
        await _clearConnection();
      }
      throw SpotifyAuthException(_messageFrom(error));
    }
  }

  String _randomUrlSafe(int byteCount) {
    final bytes = List<int>.generate(
      byteCount,
      (_) => _random.nextInt(256),
      growable: false,
    );
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  Future<void> _storeInitialTokens(
    Map<String, dynamic>? data,
    int connectionVersion,
  ) async {
    final accessToken = data?['access_token'];
    final refreshToken = data?['refresh_token'];
    final expiresIn = data?['expires_in'];
    if (accessToken is! String ||
        accessToken.isEmpty ||
        refreshToken is! String ||
        refreshToken.isEmpty ||
        expiresIn is! num ||
        expiresIn <= 0) {
      throw const SpotifyAuthException(
        'Spotify returned an incomplete session. Please try again.',
      );
    }

    try {
      await _writeTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresIn: expiresIn.toInt(),
        connectionVersion: connectionVersion,
      );
    } catch (_) {
      await _clearConnectionBestEffort();
      rethrow;
    }
  }

  Future<String> _storeRefreshedTokens(
    Map<String, dynamic>? data,
    String currentRefreshToken,
    int connectionVersion,
  ) async {
    final accessToken = data?['access_token'];
    final expiresIn = data?['expires_in'];
    if (accessToken is! String ||
        accessToken.isEmpty ||
        expiresIn is! num ||
        expiresIn <= 0) {
      throw const SpotifyAuthException(
        'Spotify returned an incomplete session. Please reconnect.',
      );
    }

    final newRefreshToken = data?['refresh_token'];
    await _writeTokens(
      accessToken: accessToken,
      refreshToken: newRefreshToken is String && newRefreshToken.isNotEmpty
          ? newRefreshToken
          : currentRefreshToken,
      expiresIn: expiresIn.toInt(),
      connectionVersion: connectionVersion,
    );
    return accessToken;
  }

  Future<void> _writeTokens({
    required String accessToken,
    required String refreshToken,
    required int expiresIn,
    required int connectionVersion,
  }) async {
    final expiresAt = DateTime.now()
        .add(Duration(seconds: expiresIn))
        .millisecondsSinceEpoch
        .toString();
    await _storeConnection(connectionVersion, () async {
      await _tokenStore.write(_accessTokenKey, accessToken);
      await _tokenStore.write(_expiresAtKey, expiresAt);
      await _tokenStore.write(_refreshTokenKey, refreshToken);
    });
  }

  Future<void> _storeConnection(
    int connectionVersion,
    Future<void> Function() write,
  ) {
    if (connectionVersion != _connectionVersion) {
      return Future.error(
        const SpotifyAuthException('Connect Spotify to continue.'),
      );
    }

    late final Future<void> pendingWrite;
    pendingWrite = Future.sync(() async {
      await write();
      if (connectionVersion != _connectionVersion) {
        throw const SpotifyAuthException('Connect Spotify to continue.');
      }
    }).whenComplete(() => _connectionWritesInFlight.remove(pendingWrite));
    _connectionWritesInFlight.add(pendingWrite);
    return pendingWrite;
  }

  Future<void> _clearConnection() async {
    Object? firstError;
    StackTrace? firstStackTrace;
    for (final key in [
      _accessTokenKey,
      _refreshTokenKey,
      _expiresAtKey,
      _appRemoteAuthorizationKey,
    ]) {
      try {
        await _tokenStore.delete(key);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStackTrace!);
    }
  }

  Future<void> _clearConnectionBestEffort() async {
    try {
      await _clearConnection();
    } catch (_) {
      // Preserve the original connection failure after attempting rollback.
    }
  }

  static Future<void> _replyToBrowser(
    HttpResponse response, {
    required bool success,
  }) async {
    try {
      response.headers.contentType = ContentType.html;
      response.write(
        '<!doctype html><html><head><meta name="viewport" '
        'content="width=device-width"></head><body>'
        '<h1>${success ? 'Almost done' : 'Connection failed'}</h1>'
        '<p>${success ? 'Return to Pacify to finish connecting Spotify.' : 'Return to Pacify and try again.'}</p>'
        '</body></html>',
      );
      await response.close();
    } on IOException {
      // The callback result is informational; browser closure does not undo it.
    }
  }

  static String _messageFrom(DioException error) {
    final data = error.response?.data;
    if (data is Map) {
      final description = data['error_description'];
      if (description is String && description.isNotEmpty) {
        return description;
      }
      final value = data['error'];
      if (value is String && value.isNotEmpty) {
        return 'Spotify could not complete sign-in: $value.';
      }
    }
    return 'Spotify could not complete sign-in. Check your connection and try again.';
  }

  static bool _isInvalidGrant(DioException error) {
    final data = error.response?.data;
    return data is Map && data['error'] == 'invalid_grant';
  }
}

Future<bool> _launchExternally(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<void> _waitUntilResumed() async {
  if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
    return;
  }
  final resumed = Completer<void>();
  final listener = AppLifecycleListener(onResume: resumed.complete);
  try {
    await resumed.future;
  } finally {
    listener.dispose();
  }
}

Future<bool> hasInternetConnection() async {
  if (!Platform.isAndroid) return true;

  try {
    return await SpotifyAuthService._appRemoteChannel.invokeMethod<bool>(
          'hasInternetConnection',
        ) ??
        false;
  } on MissingPluginException {
    return true;
  } on PlatformException {
    return false;
  }
}

Future<bool> _connectNatively(
  String clientId,
  String redirectUri,
  bool showAuthView,
) async {
  if (!Platform.isAndroid) return false;

  try {
    return await SpotifyAuthService._appRemoteChannel.invokeMethod<bool>(
          'connect',
          {
            'clientId': clientId,
            'redirectUri': redirectUri,
            'showAuthView': showAuthView,
          },
        ) ??
        false;
  } on MissingPluginException {
    return false;
  } on PlatformException catch (error) {
    if (error.code == 'spotify_not_authorized') {
      throw const SpotifyAppNotAuthorizedException();
    }
    throw SpotifyAuthException(
      error.message ??
          'Pacify could not connect to the Spotify app. Please try again.',
    );
  }
}

Future<void> _disconnectNatively() async {
  if (!Platform.isAndroid) return;

  try {
    await SpotifyAuthService._appRemoteChannel.invokeMethod<void>('disconnect');
  } on MissingPluginException {
    // Browser-only platforms have no App Remote connection to close.
  }
}
