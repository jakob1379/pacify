import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacify/features/spotify/data/services/spotify_auth_service.dart';

void main() {
  test('connect prefers the Spotify app and skips browser auth', () async {
    final store = _MemoryTokenStore();
    var browserLaunches = 0;
    final authViews = <bool>[];
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      connectToSpotifyApp: (clientId, redirectUri, showAuthView) async {
        expect(clientId, 'test-client');
        expect(redirectUri, 'http://127.0.0.1:8888/callback');
        authViews.add(showAuthView);
        return true;
      },
      launchBrowser: (_) async {
        browserLaunches++;
        return true;
      },
    );

    await service.connect();

    expect(browserLaunches, 0);
    expect(store.values['spotify.app_remote'], 'true');
    expect(await service.hasConnection(), isTrue);
    expect(await service.hasWebApiConnection(), isFalse);
    expect(authViews, [true, false]);
  });

  test('connect coalesces concurrent authorization attempts', () async {
    final nativeConnection = Completer<bool>();
    var attempts = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: _MemoryTokenStore(),
      connectToSpotifyApp: (_, __, ___) {
        attempts++;
        return nativeConnection.future;
      },
    );

    final first = service.connect();
    final second = service.connect();

    expect(identical(first, second), isTrue);
    expect(attempts, 1);
    nativeConnection.complete(true);
    await Future.wait([first, second]);

    await service.connect();
    expect(attempts, 2);
  });

  test('connection restore preserves authorization after native failure',
      () async {
    final store = _MemoryTokenStore()..values['spotify.app_remote'] = 'true';
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      connectToSpotifyApp: (_, __, ___) {
        throw const SpotifyAuthException('Spotify is temporarily unavailable.');
      },
    );

    expect(await service.hasConnection(), isFalse);
    expect(store.values['spotify.app_remote'], 'true');
  });

  test('connection restore allows offline bypass when previously authorized',
      () async {
    final store = _MemoryTokenStore()..values['spotify.app_remote'] = 'true';
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      checkInternetConnection: () async => false,
      connectToSpotifyApp: (_, __, ___) {
        throw const SpotifyAuthException('No internet connection.');
      },
    );

    expect(await service.hasConnection(), isTrue);
    expect(store.values['spotify.app_remote'], 'true');
  });

  test('connection restore clears a definitively revoked authorization',
      () async {
    final store = _MemoryTokenStore()..values['spotify.app_remote'] = 'true';
    var browserLaunches = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      connectToSpotifyApp: (_, __, ___) {
        throw const SpotifyAppNotAuthorizedException();
      },
      launchBrowser: (_) async {
        browserLaunches++;
        return false;
      },
    );

    expect(await service.hasConnection(), isFalse);
    expect(store.values['spotify.app_remote'], isNull);
    await expectLater(
      service.connect(),
      throwsA(isA<SpotifyAuthException>()),
    );
    expect(browserLaunches, 1);
  });

  test('connection restore coalesces concurrent native checks', () async {
    final store = _MemoryTokenStore()..values['spotify.app_remote'] = 'true';
    final nativeConnection = Completer<bool>();
    var attempts = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      connectToSpotifyApp: (_, __, ___) {
        attempts++;
        return nativeConnection.future;
      },
    );

    final first = service.hasConnection();
    final second = service.hasConnection();
    expect(identical(first, second), isTrue);

    nativeConnection.complete(true);
    expect(await first, isTrue);
    expect(await second, isTrue);
    expect(attempts, 1);
  });

  test('disconnect invalidates a native connection restore', () async {
    final store = _MemoryTokenStore()..values['spotify.app_remote'] = 'true';
    final nativeConnection = Completer<bool>();
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      connectToSpotifyApp: (_, __, ___) => nativeConnection.future,
      disconnectFromSpotifyApp: () async {
        nativeConnection.complete(false);
      },
    );

    final restore = service.hasConnection();
    await Future<void>.delayed(Duration.zero);
    await service.disconnect();

    expect(await restore, isFalse);
    expect(store.values, isEmpty);
  });

  test('silent native restore times out and ignores a late success', () async {
    final store = _MemoryTokenStore()..values['spotify.app_remote'] = 'true';
    final nativeConnection = Completer<bool>();
    final events = <String>[];
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      nativeConnectionTimeout: Duration.zero,
      connectToSpotifyApp: (_, __, ___) {
        events.add('native');
        return nativeConnection.future;
      },
      disconnectFromSpotifyApp: () async {
        events.add('cancel-native');
        throw PlatformException(code: 'native_disconnect_failed');
      },
    );

    expect(await service.hasConnection(), isFalse);
    nativeConnection.complete(true);
    await Future<void>.delayed(Duration.zero);

    expect(events, ['native', 'cancel-native']);
  });

  test('interactive native authorization is not cut off by restore timeout',
      () async {
    final nativeConnection = Completer<bool>();
    var browserLaunches = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: _MemoryTokenStore(),
      nativeConnectionTimeout: Duration.zero,
      authorizationTimeout: const Duration(minutes: 1),
      connectToSpotifyApp: (_, __, showAuthView) {
        expect(showAuthView, isTrue);
        return nativeConnection.future;
      },
      launchBrowser: (_) async {
        browserLaunches++;
        return false;
      },
    );

    final connection = service.connect();
    await Future<void>.delayed(Duration.zero);
    expect(browserLaunches, 0);

    nativeConnection.complete(true);
    await connection;
    expect(browserLaunches, 0);
  });

  test('native persistence failure tears down the connection', () async {
    final store = _FailingWriteTokenStore('spotify.app_remote');
    var nativeDisconnects = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      connectToSpotifyApp: (_, __, ___) async => true,
      disconnectFromSpotifyApp: () async {
        nativeDisconnects++;
      },
    );

    await expectLater(
      service.connect(),
      throwsA(isA<SpotifyAuthException>()),
    );

    expect(store.values, isEmpty);
    expect(nativeDisconnects, 1);
  });

  test('connect reports when the fixed callback port is unavailable', () async {
    final blocker = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      8888,
    );
    var browserLaunches = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: _MemoryTokenStore(),
      connectToSpotifyApp: (_, __, ___) async => false,
      launchBrowser: (_) async {
        browserLaunches++;
        return true;
      },
    );

    try {
      await expectLater(
        service.connect(),
        throwsA(
          isA<SpotifyAuthException>().having(
            (error) => error.message,
            'message',
            contains('port 8888'),
          ),
        ),
      );
      expect(browserLaunches, 0);
    } finally {
      await blocker.close(force: true);
    }
  });

  test('disconnect clears only Spotify credentials', () async {
    final store = _MemoryTokenStore()
      ..values.addAll({
        'spotify.access_token': 'access-token',
        'spotify.refresh_token': 'refresh-token',
        'spotify.expires_at': '123',
        'spotify.app_remote': 'true',
        'unrelated': 'keep-me',
      });
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
    );

    await service.disconnect();

    expect(store.values, {'unrelated': 'keep-me'});
    expect(await service.hasConnection(), isFalse);
  });

  test('disconnect attempts every credential deletion after a failure',
      () async {
    final store = _FailingDeleteTokenStore('spotify.refresh_token')
      ..values.addAll({
        'spotify.access_token': 'access-token',
        'spotify.refresh_token': 'refresh-token',
        'spotify.expires_at': '123',
        'spotify.app_remote': 'true',
        'unrelated': 'keep-me',
      });
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
    );

    await expectLater(service.disconnect(), throwsA(isA<StateError>()));

    expect(
      store.values,
      {
        'spotify.refresh_token': 'refresh-token',
        'unrelated': 'keep-me',
      },
    );
  });

  test('disconnect succeeds when native teardown fails', () async {
    final store = _MemoryTokenStore()
      ..values.addAll({
        'spotify.refresh_token': 'refresh-token',
        'spotify.app_remote': 'true',
      });
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: store,
      disconnectFromSpotifyApp: () {
        throw PlatformException(code: 'native_disconnect_failed');
      },
    );

    await service.disconnect();

    expect(store.values, isEmpty);
    expect(await service.hasConnection(), isFalse);
  });

  test('disconnect wins a token refresh race', () async {
    final store = _MemoryTokenStore()
      ..values.addAll({
        'spotify.access_token': 'expired-access-token',
        'spotify.refresh_token': 'refresh-token',
        'spotify.expires_at': '0',
      });
    final requestStarted = Completer<void>();
    final releaseRequest = Completer<void>();
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            requestStarted.complete();
            await releaseRequest.future;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'access_token': 'late-access-token',
                  'expires_in': 3600,
                },
              ),
            );
          },
        ),
      );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
    );

    final refresh = service.getWebApiAccessToken();
    await requestStarted.future;
    await service.disconnect();
    releaseRequest.complete();

    await expectLater(refresh, throwsA(isA<SpotifyAuthException>()));
    expect(store.values, isEmpty);
    expect(await service.hasConnection(), isFalse);
  });

  test('disconnect invalidates a token write already in progress', () async {
    final store = _BlockingTokenStore()
      ..values.addAll({
        'spotify.access_token': 'expired-access-token',
        'spotify.refresh_token': 'refresh-token',
        'spotify.expires_at': '0',
      });
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'access_token': 'new-access-token',
                  'expires_in': 3600,
                },
              ),
            );
          },
        ),
      );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
    );

    final refresh = service.getWebApiAccessToken();
    final refreshFailure = expectLater(
      refresh,
      throwsA(isA<SpotifyAuthException>()),
    );
    await store.writeStarted.future;
    final disconnect = service.disconnect();
    store.releaseWrite.complete();

    await disconnect;
    await refreshFailure;
    expect(store.values, isEmpty);
  });

  test('disconnect waits for every overlapping connection write', () async {
    final store = _KeyBlockingTokenStore('spotify.app_remote')
      ..values.addAll({
        'spotify.access_token': 'expired-access-token',
        'spotify.refresh_token': 'refresh-token',
        'spotify.expires_at': '0',
      });
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'access_token': 'new-access-token',
                  'expires_in': 3600,
                },
              ),
            );
          },
        ),
      );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
      connectToSpotifyApp: (_, __, ___) async => true,
    );

    final connect = service.connect();
    final connectFailure = expectLater(
      connect,
      throwsA(isA<SpotifyAuthException>()),
    );
    await store.writeStarted.future;
    expect(await service.getWebApiAccessToken(), 'new-access-token');

    var disconnectCompleted = false;
    final disconnect = service.disconnect().then((_) {
      disconnectCompleted = true;
    });
    await Future<void>.delayed(Duration.zero);
    expect(disconnectCompleted, isFalse);

    store.releaseWrite.complete();
    await disconnect;
    await connectFailure;
    expect(store.values, isEmpty);
  });

  test('disconnect cancels browser auth and allows an immediate retry',
      () async {
    final firstLaunch = Completer<void>();
    final secondLaunch = Completer<void>();
    var launches = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      tokenStore: _MemoryTokenStore(),
      connectToSpotifyApp: (_, __, ___) async => false,
      launchBrowser: (_) async {
        launches++;
        (launches == 1 ? firstLaunch : secondLaunch).complete();
        return true;
      },
    );

    final firstConnection = service.connect();
    await firstLaunch.future;
    final firstCancellation = expectLater(
      firstConnection,
      throwsA(isA<SpotifyAuthException>()),
    );
    await service.disconnect();
    await firstCancellation;

    final secondConnection = service.connect();
    await secondLaunch.future;
    expect(launches, 2);
    final secondCancellation = expectLater(
      secondConnection,
      throwsA(isA<SpotifyAuthException>()),
    );
    await service.disconnect();
    await secondCancellation;
  });

  test('connect uses PKCE, verifies the callback, and stores tokens', () async {
    final store = _MemoryTokenStore();
    final dio = Dio();
    late RequestOptions tokenRequest;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          tokenRequest = options;
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'access_token': 'access-token',
                'refresh_token': 'refresh-token',
                'expires_in': 3600,
              },
            ),
          );
        },
      ),
    );

    late Uri authorizationUri;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
      waitUntilForeground: () async {},
      connectToSpotifyApp: (_, __, ___) async => false,
      launchBrowser: (uri) async {
        authorizationUri = uri;
        final redirectUri = Uri.parse(uri.queryParameters['redirect_uri']!);
        unawaited(
          () async {
            await _sendCallback(
              redirectUri.replace(path: '/not-the-callback'),
              state: 'ignored',
            );
            await _sendCallback(
              redirectUri,
              code: 'authorization-code',
              state: uri.queryParameters['state']!,
            );
          }(),
        );
        return true;
      },
    );

    await service.connect();

    final tokenData = tokenRequest.data as Map<String, dynamic>;
    final verifier = tokenData['code_verifier'] as String;
    final expectedChallenge = base64Url
        .encode(sha256.convert(utf8.encode(verifier)).bytes)
        .replaceAll('=', '');

    expect(authorizationUri.host, 'accounts.spotify.com');
    expect(authorizationUri.path, '/authorize');
    expect(authorizationUri.queryParameters['response_type'], 'code');
    expect(authorizationUri.queryParameters['code_challenge_method'], 'S256');
    expect(
      authorizationUri.queryParameters['code_challenge'],
      expectedChallenge,
    );
    expect(verifier.length, inInclusiveRange(43, 128));
    expect(
      authorizationUri.queryParameters['scope'],
      'user-read-playback-state user-modify-playback-state',
    );
    expect(tokenRequest.contentType, Headers.formUrlEncodedContentType);
    expect(tokenData['client_id'], 'test-client');
    expect(tokenData['grant_type'], 'authorization_code');
    expect(tokenData['code'], 'authorization-code');
    expect(
      tokenData['redirect_uri'],
      authorizationUri.queryParameters['redirect_uri'],
    );
    expect(tokenData.containsKey('client_secret'), isFalse);
    expect(await service.hasConnection(), isTrue);
    expect(await service.hasWebApiConnection(), isTrue);
    expect(await service.getWebApiAccessToken(), 'access-token');
    expect(store.values['spotify.refresh_token'], 'refresh-token');
  });

  test('browser persistence failure clears partial tokens', () async {
    final store = _FailingWriteTokenStore('spotify.refresh_token');
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'access_token': 'access-token',
                  'refresh_token': 'refresh-token',
                  'expires_in': 3600,
                },
              ),
            );
          },
        ),
      );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
      waitUntilForeground: () async {},
      connectToSpotifyApp: (_, __, ___) async => false,
      launchBrowser: (uri) async {
        unawaited(
          _sendCallback(
            Uri.parse(uri.queryParameters['redirect_uri']!),
            code: 'authorization-code',
            state: uri.queryParameters['state']!,
          ),
        );
        return true;
      },
    );

    await expectLater(
      service.connect(),
      throwsA(isA<SpotifyAuthException>()),
    );

    expect(store.values, isEmpty);
  });

  test('connect rejects a callback with the wrong state', () async {
    var tokenRequests = 0;
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          tokenRequests++;
          handler.reject(
            DioException(requestOptions: options),
          );
        },
      ),
    );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: _MemoryTokenStore(),
      connectToSpotifyApp: (_, __, ___) async => false,
      launchBrowser: (uri) async {
        unawaited(
          _sendCallback(
            Uri.parse(uri.queryParameters['redirect_uri']!),
            code: 'authorization-code',
            state: 'wrong-state',
          ),
        );
        return true;
      },
    );

    await expectLater(
      service.connect(),
      throwsA(
        isA<SpotifyAuthException>().having(
          (error) => error.message,
          'message',
          contains('could not be verified'),
        ),
      ),
    );
    expect(tokenRequests, 0);
  });

  test('exchanges the code only after Pacify returns to the foreground',
      () async {
    final foreground = Completer<void>();
    var tokenRequests = 0;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            tokenRequests++;
            handler.reject(
              DioException.badResponse(
                statusCode: 400,
                requestOptions: options,
                response: Response<Map<String, dynamic>>(
                  requestOptions: options,
                  statusCode: 400,
                  data: {'error': 'invalid_grant'},
                ),
              ),
            );
          },
        ),
      );
    final browserPage = Completer<String>();
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: _MemoryTokenStore(),
      waitUntilForeground: () => foreground.future,
      connectToSpotifyApp: (_, __, ___) async => false,
      launchBrowser: (uri) async {
        browserPage.complete(
          _readCallback(
            Uri.parse(uri.queryParameters['redirect_uri']!),
            code: 'authorization-code',
            state: uri.queryParameters['state']!,
          ),
        );
        return true;
      },
    );

    final connection = expectLater(
      service.connect(),
      throwsA(
        isA<SpotifyAuthException>().having(
          (error) => error.message,
          'message',
          contains('invalid_grant'),
        ),
      ),
    );

    expect(await browserPage.future, contains('Return to Pacify to finish'));
    expect(tokenRequests, 0);

    foreground.complete();
    await connection;
    expect(tokenRequests, 1);
  });

  test('disconnect before returning to Pacify stops the code exchange',
      () async {
    final browserDone = Completer<void>();
    final foreground = Completer<void>();
    var tokenRequests = 0;
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              tokenRequests++;
              handler.reject(DioException(requestOptions: options));
            },
          ),
        ),
      tokenStore: _MemoryTokenStore(),
      waitUntilForeground: () {
        browserDone.complete();
        return foreground.future;
      },
      connectToSpotifyApp: (_, __, ___) async => false,
      disconnectFromSpotifyApp: () async {},
      launchBrowser: (uri) async {
        unawaited(
          _readCallback(
            Uri.parse(uri.queryParameters['redirect_uri']!),
            code: 'authorization-code',
            state: uri.queryParameters['state']!,
          ),
        );
        return true;
      },
    );

    final connection = expectLater(
      service.connect(),
      throwsA(
        isA<SpotifyAuthException>().having(
          (error) => error.message,
          'message',
          'Spotify connection was cancelled.',
        ),
      ),
    );
    await browserDone.future;
    await service.disconnect();
    foreground.complete();

    await connection;
    expect(tokenRequests, 0);
  });

  test('connect reports denied and incomplete callbacks', () async {
    final failures = <({String? code, String? error, String message})>[
      (code: null, error: 'access_denied', message: 'cancelled'),
      (code: null, error: null, message: 'did not return'),
      (code: '', error: null, message: 'did not return'),
    ];

    for (final failure in failures) {
      var tokenRequests = 0;
      final dio = Dio()
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) {
              tokenRequests++;
              handler.reject(DioException(requestOptions: options));
            },
          ),
        );
      final service = SpotifyAuthService(
        clientId: 'test-client',
        dio: dio,
        tokenStore: _MemoryTokenStore(),
        connectToSpotifyApp: (_, __, ___) async => false,
        launchBrowser: (uri) async {
          unawaited(
            _sendCallback(
              Uri.parse(uri.queryParameters['redirect_uri']!),
              code: failure.code,
              error: failure.error,
              state: uri.queryParameters['state']!,
            ),
          );
          return true;
        },
      );

      await expectLater(
        service.connect(),
        throwsA(
          isA<SpotifyAuthException>().having(
            (error) => error.message,
            'message',
            contains(failure.message),
          ),
        ),
      );
      expect(tokenRequests, 0);
    }
  });

  test('refresh keeps the current refresh token when none is rotated',
      () async {
    final store = _MemoryTokenStore()
      ..values.addAll({
        'spotify.access_token': 'expired-access-token',
        'spotify.refresh_token': 'refresh-token',
        'spotify.expires_at': '0',
      });
    final dio = Dio();
    late RequestOptions refreshRequest;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          refreshRequest = options;
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'access_token': 'new-access-token',
                'expires_in': 3600,
              },
            ),
          );
        },
      ),
    );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
    );

    expect(await service.getWebApiAccessToken(), 'new-access-token');
    expect(store.values['spotify.refresh_token'], 'refresh-token');
    expect(
      refreshRequest.data,
      containsPair('grant_type', 'refresh_token'),
    );
    expect(
      (refreshRequest.data as Map<String, dynamic>).containsKey(
        'client_secret',
      ),
      isFalse,
    );
  });

  test('refresh coalesces concurrent token requests', () async {
    final store = _MemoryTokenStore()
      ..values.addAll({
        'spotify.access_token': 'expired-access-token',
        'spotify.refresh_token': 'refresh-token',
        'spotify.expires_at': '0',
      });
    final requestStarted = Completer<void>();
    final releaseRequest = Completer<void>();
    var requests = 0;
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            requests++;
            requestStarted.complete();
            await releaseRequest.future;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'access_token': 'new-access-token',
                  'expires_in': 3600,
                },
              ),
            );
          },
        ),
      );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
    );

    final first = service.getWebApiAccessToken();
    final second = service.getWebApiAccessToken();
    await requestStarted.future;
    expect(requests, 1);
    releaseRequest.complete();

    expect(
      await Future.wait([first, second]),
      everyElement('new-access-token'),
    );
    expect(requests, 1);
  });

  test('refresh clears a revoked Spotify session', () async {
    final store = _MemoryTokenStore()
      ..values.addAll({
        'spotify.access_token': 'expired-access-token',
        'spotify.refresh_token': 'revoked-refresh-token',
        'spotify.expires_at': '0',
        'spotify.app_remote': 'true',
      });
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.reject(
            DioException.badResponse(
              statusCode: 400,
              requestOptions: options,
              response: Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 400,
                data: {
                  'error': 'invalid_grant',
                  'error_description': 'Refresh token revoked',
                },
              ),
            ),
          );
        },
      ),
    );
    final service = SpotifyAuthService(
      clientId: 'test-client',
      dio: dio,
      tokenStore: store,
    );

    await expectLater(
      service.getWebApiAccessToken(),
      throwsA(isA<SpotifyAuthException>()),
    );
    expect(store.values, isEmpty);
    expect(await service.hasConnection(), isFalse);
  });
}

Future<void> _sendCallback(
  Uri redirectUri, {
  String? code,
  String? error,
  required String state,
}) async {
  await _readCallback(
    redirectUri,
    code: code,
    error: error,
    state: state,
  );
}

Future<String> _readCallback(
  Uri redirectUri, {
  String? code,
  String? error,
  required String state,
}) async {
  await Future<void>.delayed(Duration.zero);
  final client = HttpClient();
  try {
    final request = await client.getUrl(
      redirectUri.replace(
        queryParameters: {
          'state': state,
          if (code != null) 'code': code,
          if (error != null) 'error': error,
        },
      ),
    );
    final response = await request.close();
    return response.transform(utf8.decoder).join();
  } finally {
    client.close(force: true);
  }
}

class _MemoryTokenStore extends SpotifyTokenStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _BlockingTokenStore extends _MemoryTokenStore {
  final writeStarted = Completer<void>();
  final releaseWrite = Completer<void>();
  bool _hasBlocked = false;

  @override
  Future<void> write(String key, String value) async {
    if (!_hasBlocked) {
      _hasBlocked = true;
      writeStarted.complete();
      await releaseWrite.future;
    }
    await super.write(key, value);
  }
}

class _FailingDeleteTokenStore extends _MemoryTokenStore {
  _FailingDeleteTokenStore(this.failingKey);

  final String failingKey;
  bool _hasFailed = false;

  @override
  Future<void> delete(String key) async {
    if (!_hasFailed && key == failingKey) {
      _hasFailed = true;
      throw StateError('secure storage delete failed');
    }
    await super.delete(key);
  }
}

class _FailingWriteTokenStore extends _MemoryTokenStore {
  _FailingWriteTokenStore(this.failingKey);

  final String failingKey;
  bool _hasFailed = false;

  @override
  Future<void> write(String key, String value) async {
    if (!_hasFailed && key == failingKey) {
      _hasFailed = true;
      throw StateError('secure storage write failed');
    }
    await super.write(key, value);
  }
}

class _KeyBlockingTokenStore extends _MemoryTokenStore {
  _KeyBlockingTokenStore(this.blockedKey);

  final String blockedKey;
  final writeStarted = Completer<void>();
  final releaseWrite = Completer<void>();
  bool _hasBlocked = false;

  @override
  Future<void> write(String key, String value) async {
    if (!_hasBlocked && key == blockedKey) {
      _hasBlocked = true;
      writeStarted.complete();
      await releaseWrite.future;
    }
    await super.write(key, value);
  }
}
