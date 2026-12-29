import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacify/features/cadence_detector/data/services/foreground_service.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/background_onboarding_page.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_page.dart';
import 'package:pacify/features/settings/presentation/pages/settings_page.dart';
import 'package:pacify/features/spotify/data/services/spotify_auth_service.dart';
import 'package:pacify/features/spotify/presentation/pages/spotify_onboarding_page.dart';
import 'package:pacify/main.dart';

void main() {
  testWidgets('explains Pacify and connects Spotify', (tester) async {
    final semantics = tester.ensureSemantics();
    var connected = false;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: SpotifyOnboardingPage(
            connect: () async {},
            onConnected: () => connected = true,
          ),
        ),
      );

      expect(find.text('Music that keeps up with your feet'), findsOneWidget);
      expect(
        find.textContaining('will choose music that fits your cadence'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Connect Spotify'), findsOneWidget);

      final connectButton = find.bySemanticsLabel('Connect Spotify');
      await tester.ensureVisible(connectButton);
      await tester.tap(connectButton);
      await tester.pump();

      expect(connected, isTrue);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('shows an accessible error and allows another attempt', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var attempts = 0;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: SpotifyOnboardingPage(
            connect: () async {
              attempts++;
              throw const SpotifyAuthException('Connection was cancelled.');
            },
            onConnected: () {},
          ),
        ),
      );

      final connectButton = find.bySemanticsLabel('Connect Spotify');
      await tester.ensureVisible(connectButton);
      await tester.tap(connectButton);
      await tester.pump();

      expect(attempts, 1);
      expect(find.text('Connection was cancelled.'), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Connection was cancelled.')),
        containsSemantics(isLiveRegion: true),
      );

      await tester.ensureVisible(connectButton);
      await tester.tap(connectButton);
      await tester.pump();
      expect(attempts, 2);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('disables Spotify connection while offline', (tester) async {
    final semantics = tester.ensureSemantics();
    var attempts = 0;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: SpotifyOnboardingPage(
            connect: () async => attempts++,
            checkInternetConnection: () async => false,
            onConnected: () {},
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('You’re offline. Connect to the internet to link Spotify.'),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(
          find.bySemanticsLabel('Connect Spotify, unavailable while offline'),
        ),
        containsSemantics(
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
        ),
      );
      await tester.tap(find.text('Connect Spotify'));
      expect(attempts, 0);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('shows why sign-in failed even when the phone is offline', (
    tester,
  ) async {
    final connection = Completer<void>();
    var isOnline = true;
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () => connection.future,
          checkInternetConnection: () async => isOnline,
          onConnected: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.text('Connect Spotify'));
    await tester.tap(find.text('Connect Spotify'));
    await tester.pump();

    isOnline = false;
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    connection.completeError(const SpotifyAuthException('Spotify said no.'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Spotify said no.'), findsOneWidget);
    expect(find.textContaining('You’re offline'), findsOneWidget);

    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();

    expect(find.text('Spotify said no.'), findsOneWidget);
  });

  testWidgets('Spotify can be skipped in short windows after a long error', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    for (final size in [const Size(568, 320), const Size(540, 240)]) {
      tester.view.physicalSize = size;
      var skipped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: SpotifyOnboardingPage(
            key: ValueKey(size),
            connect: () async => throw const SpotifyAuthException(
              'Spotify sign-in port is unavailable. Close other apps using '
              'port 8888 and try again.',
            ),
            onConnected: () {},
            onSkip: () => skipped = true,
          ),
        ),
      );
      await tester.tap(find.text('Connect Spotify'));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('port 8888'), findsOneWidget);

      await tester.ensureVisible(find.text('Continue without Spotify'));
      await tester.pump();
      await tester.tap(find.text('Continue without Spotify'));
      expect(skipped, isTrue);
    }
  });

  testWidgets('shows progress and prevents duplicate connection attempts', (
    tester,
  ) async {
    final connection = Completer<void>();
    var attempts = 0;
    var connected = false;
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () {
            attempts++;
            return connection.future;
          },
          onConnected: () => connected = true,
        ),
      ),
    );

    final connectButton = find.text('Connect Spotify');
    await tester.ensureVisible(connectButton);
    await tester.tap(connectButton);
    await tester.pump();

    expect(attempts, 1);
    expect(
      find.text('Finish signing in with Spotify, then come back here.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Connecting…'));
    await tester.pump();
    expect(attempts, 1);

    connection.complete();
    await tester.pump();
    expect(connected, isTrue);
  });

  testWidgets('reports a completed connection after onboarding unmounts', (
    tester,
  ) async {
    final connection = Completer<void>();
    var connected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () => connection.future,
          onConnected: () => connected++,
        ),
      ),
    );

    await tester.ensureVisible(find.text('Connect Spotify'));
    await tester.tap(find.text('Connect Spotify'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

    connection.complete();
    await tester.pump();

    expect(connected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recovers when Spotify authorization stalls', (tester) async {
    final pendingConnections = [Completer<void>(), Completer<void>()];
    var attempts = 0;
    var cancellations = 0;
    var connected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () {
            return pendingConnections[attempts++].future;
          },
          cancelConnect: () async {
            pendingConnections[cancellations++].completeError(
              const SpotifyAuthException('Connection was cancelled.'),
            );
          },
          onConnected: () => connected++,
        ),
      ),
    );

    await tester.ensureVisible(find.text('Connect Spotify'));
    await tester.tap(find.text('Connect Spotify'));
    await tester.pump(spotifyConnectionTimeout);
    await tester.pump();

    expect(
      find.text('Pacify could not connect to Spotify. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Connect Spotify'), findsOneWidget);
    expect(attempts, 1);
    expect(cancellations, 1);

    await tester.tap(find.text('Connect Spotify'));
    await tester.pump();
    expect(attempts, 2);

    pendingConnections[1].complete();
    await tester.pump();
    expect(connected, 1);
  });

  testWidgets('observes a late connection when cancellation fails', (
    tester,
  ) async {
    final connection = Completer<void>();
    var connected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () => connection.future,
          cancelConnect: () async {
            throw StateError('native cancellation failed');
          },
          onConnected: () => connected++,
        ),
      ),
    );

    await tester.ensureVisible(find.text('Connect Spotify'));
    await tester.tap(find.text('Connect Spotify'));
    await tester.pump(spotifyConnectionTimeout);
    await tester.pump();

    expect(
      find.text('Pacify could not connect to Spotify. Please try again.'),
      findsOneWidget,
    );
    connection.complete();
    await tester.pump();

    expect(connected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('recovers when connection cancellation stalls', (tester) async {
    final connection = Completer<void>();
    final cancellation = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () => connection.future,
          cancelConnect: () => cancellation.future,
          onConnected: () {},
        ),
      ),
    );

    await tester.ensureVisible(find.text('Connect Spotify'));
    await tester.tap(find.text('Connect Spotify'));
    await tester.pump(spotifyConnectionTimeout);
    await tester.pump(spotifyCancellationTimeout);
    await tester.pump();

    expect(find.text('Connect Spotify'), findsOneWidget);
    expect(
      find.text('Pacify could not connect to Spotify. Please try again.'),
      findsOneWidget,
    );

    cancellation.complete();
    connection.completeError(
      const SpotifyAuthException('Connection was cancelled.'),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('reports late success after timed-out page is replaced', (
    tester,
  ) async {
    final connection = Completer<void>();
    final cancellation = Completer<void>();
    var connected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () => connection.future,
          cancelConnect: () => cancellation.future,
          onConnected: () => connected++,
        ),
      ),
    );

    await tester.ensureVisible(find.text('Connect Spotify'));
    await tester.tap(find.text('Connect Spotify'));
    await tester.pump(spotifyConnectionTimeout);
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

    cancellation.completeError(StateError('native cancellation failed'));
    await tester.pump();
    connection.complete();
    await tester.pump();

    expect(connected, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('app gate opens onboarding when Spotify is not connected', (
    tester,
  ) async {
    await tester.pumpWidget(
      MyApp(spotifyAuthService: _DisconnectedSpotifyAuthService()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(SpotifyOnboardingPage), findsOneWidget);
    expect(find.text('Music that keeps up with your feet'), findsOneWidget);
    expect(find.text('Continue without Spotify'), findsOneWidget);
  });

  testWidgets(
      'user can skip Spotify onboarding and connect later from settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      MyApp(spotifyAuthService: _DisconnectedSpotifyAuthService()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final skipButton = find.text('Continue without Spotify');
    await tester.ensureVisible(skipButton);
    await tester.tap(skipButton);
    await tester.pump();

    expect(find.byType(SpotifyOnboardingPage), findsNothing);
    expect(find.byType(CadencePage), findsOneWidget);

    await tester.tap(find.byTooltip('Open settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('Spotify is not connected'), findsOneWidget);
    expect(find.text('Connect Spotify'), findsOneWidget);

    await tester.tap(find.text('Connect Spotify'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(SettingsPage), findsNothing);
    expect(find.byType(SpotifyOnboardingPage), findsOneWidget);
  });

  testWidgets('onboarding asks to run in the background after Spotify', (
    tester,
  ) async {
    final trackingService = _RestrictedTrackingService();
    await tester.pumpWidget(
      MyApp(
        spotifyAuthService: _DisconnectedSpotifyAuthService(),
        trackingService: trackingService,
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Continue without Spotify'));
    await tester.pump();

    expect(find.byType(CadencePage), findsNothing);
    expect(trackingService.requests, 0);

    await tester.tap(find.text('Allow background use'));
    await tester.pump();

    expect(trackingService.requests, 1);
    expect(find.byType(CadencePage), findsOneWidget);
  });

  testWidgets('connected users can decline background use', (tester) async {
    final trackingService = _RestrictedTrackingService();
    await tester.pumpWidget(
      MyApp(
        spotifyAuthService: _ConnectedSpotifyAuthService(),
        trackingService: trackingService,
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Not now'));
    await tester.pump();

    expect(trackingService.requests, 0);
    expect(find.byType(CadencePage), findsOneWidget);
  });

  Future<void> openSettings(
    WidgetTester tester,
    TrackingServiceController trackingService,
  ) async {
    await tester.pumpWidget(
      MyApp(
        spotifyAuthService: _ConnectedSpotifyAuthService(),
        trackingService: trackingService,
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Not now'));
    await tester.pump();
    await tester.tap(find.byTooltip('Open settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('settings can turn off battery optimization', (tester) async {
    final trackingService = _RestrictedTrackingService();
    await openSettings(tester, trackingService);
    expect(find.textContaining('Battery optimization is on'), findsOneWidget);

    await tester.tap(find.text('Allow background use'));
    await tester.pump();
    expect(trackingService.requests, 1);
    expect(find.textContaining('Battery optimization is on'), findsOneWidget);
    expect(find.textContaining('is still on'), findsOneWidget);

    trackingService.grantsRequests = true;
    await tester.tap(find.text('Allow background use'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.text('Battery optimization is off for Pacify.'),
      findsOneWidget,
    );
    expect(find.text('Allow background use'), findsNothing);
    expect(find.textContaining('is still on'), findsNothing);
  });

  testWidgets('settings makes no battery claim when the check fails', (
    tester,
  ) async {
    final trackingService = _RestrictedTrackingService();
    await openSettings(tester, trackingService);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    trackingService.allowed = null;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.textContaining('Battery optimization'), findsNothing);
  });

  testWidgets('settings notices a battery change made outside the app', (
    tester,
  ) async {
    final trackingService = _RestrictedTrackingService();
    await openSettings(tester, trackingService);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    trackingService.allowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(
      find.text('Battery optimization is off for Pacify.'),
      findsOneWidget,
    );
  });

  testWidgets('offline users can continue without Spotify', (tester) async {
    var skipped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: SpotifyOnboardingPage(
          connect: () async {},
          checkInternetConnection: () async => false,
          onConnected: () {},
          onSkip: () => skipped = true,
        ),
      ),
    );
    await tester.pump();

    final skipButton = find.text('Continue without Spotify');
    await tester.ensureVisible(skipButton);
    await tester.tap(skipButton);
    await tester.pump();

    expect(skipped, isTrue);
  });

  testWidgets('connected app can disconnect Spotify from settings', (
    tester,
  ) async {
    final service = _ConnectedSpotifyAuthService();
    await tester.pumpWidget(
      MyApp(spotifyAuthService: service),
    );
    await tester.pump();

    expect(find.byType(SpotifyOnboardingPage), findsNothing);
    expect(find.byType(CadencePage), findsOneWidget);

    final openSettings = find.byTooltip('Open settings');
    expect(tester.getSize(openSettings), const Size(48, 48));
    expect(find.byType(PopupMenuButton<void>), findsNothing);
    await tester.tap(openSettings);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.text('Spotify is connected'), findsOneWidget);
    expect(find.text('Disconnect Spotify'), findsOneWidget);

    await tester.tap(find.text('Disconnect Spotify'));
    await tester.pump();
    expect(find.text('Disconnect Spotify?'), findsOneWidget);
    expect(service.disconnected, isFalse);

    await tester.tap(find.text('Stay connected'));
    await tester.pump();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(service.disconnected, isFalse);

    await tester.tap(find.text('Disconnect Spotify'));
    await tester.pump();
    await tester.tap(find.text('Disconnect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(service.disconnected, isTrue);
    expect(find.byType(SpotifyOnboardingPage), findsOneWidget);
  });

  testWidgets('disconnect failure keeps settings available', (
    tester,
  ) async {
    await tester.pumpWidget(
      MyApp(spotifyAuthService: _FailingDisconnectSpotifyAuthService()),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Open settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Disconnect Spotify'));
    await tester.pump();
    await tester.tap(find.text('Disconnect'));
    await tester.pump();

    expect(find.byType(SettingsPage), findsOneWidget);
    expect(
      find.text('Pacify could not disconnect Spotify. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('late disconnect completion returns to onboarding', (
    tester,
  ) async {
    final service = _PendingDisconnectSpotifyAuthService();
    await tester.pumpWidget(MyApp(spotifyAuthService: service));
    await tester.pump();

    await tester.tap(find.byTooltip('Open settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Disconnect Spotify'));
    await tester.pump();
    await tester.tap(find.text('Disconnect'));
    await tester.pump(spotifyDisconnectTimeout);
    await tester.pump();

    expect(find.byType(SettingsPage), findsOneWidget);
    expect(
      find.text('Pacify could not disconnect Spotify. Please try again.'),
      findsOneWidget,
    );

    service.disconnectCompleter.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SpotifyOnboardingPage), findsOneWidget);
  });

  testWidgets('late disconnect completion closes a retry dialog', (
    tester,
  ) async {
    final service = _PendingDisconnectSpotifyAuthService();
    await tester.pumpWidget(MyApp(spotifyAuthService: service));
    await tester.pump();

    await tester.tap(find.byTooltip('Open settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Disconnect Spotify'));
    await tester.pump();
    await tester.tap(find.text('Disconnect'));
    await tester.pump(spotifyDisconnectTimeout);
    await tester.pump();

    await tester.tap(find.text('Disconnect Spotify'));
    await tester.pump();
    expect(find.text('Disconnect Spotify?'), findsOneWidget);

    service.disconnectCompleter.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SettingsPage), findsNothing);
    expect(find.text('Disconnect Spotify?'), findsNothing);
    expect(find.byType(SpotifyOnboardingPage), findsOneWidget);
  });

  testWidgets('partial disconnect failure keeps settings available', (
    tester,
  ) async {
    await tester.pumpWidget(
      MyApp(spotifyAuthService: _PartiallyDisconnectedSpotifyAuthService()),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('Open settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Disconnect Spotify'));
    await tester.pump();
    await tester.tap(find.text('Disconnect'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SettingsPage), findsOneWidget);
    expect(
      find.text('Pacify could not disconnect Spotify. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('settings supports narrow and landscape layouts', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    try {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        for (final size in [const Size(320, 568), const Size(568, 320)]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(brightness: brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: SettingsPage(
                disconnectSpotify: () async {},
                trackingService: _RestrictedTrackingService(),
              ),
            ),
          );
          await tester.pump();

          expect(find.text('Settings'), findsOneWidget);
          expect(find.text('Disconnect Spotify'), findsOneWidget);
          expect(find.text('Allow background use'), findsOneWidget);
          expect(
            tester.getSemantics(find.text('Settings')),
            containsSemantics(
              label: 'Settings',
              isHeader: true,
              namesRoute: true,
            ),
          );
          await tester.ensureVisible(find.text('Disconnect Spotify'));
          await tester.tap(find.text('Disconnect Spotify'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(
            tester.getSemantics(find.text('Disconnect Spotify?')),
            containsSemantics(namesRoute: true),
          );
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('Stay connected'));
          await tester.pump();
          await tester.tap(find.text('Stay connected'));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
        }
      }
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('onboarding supports light, dark, narrow, and landscape layouts',
      (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final size in [const Size(320, 568), const Size(568, 320)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: SpotifyOnboardingPage(
              connect: () async {},
              onConnected: () {},
              onSkip: () {},
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Music that keeps up with your feet'), findsOneWidget);
        expect(find.text('Connect Spotify'), findsOneWidget);
        expect(find.text('Continue without Spotify'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets(
      'background step supports light, dark, narrow, and landscape layouts', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final size in [const Size(320, 568), const Size(568, 320)]) {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: BackgroundOnboardingPage(
              allow: () async {},
              onDone: () {},
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Track your whole run'), findsOneWidget);
        expect(find.text('Allow background use'), findsOneWidget);
        expect(find.text('Not now'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });
}

class _RestrictedTrackingService extends TrackingServiceController {
  int requests = 0;
  bool? allowed = false;
  bool grantsRequests = false;

  @override
  Future<bool?> canRunInBackground() async => allowed;

  @override
  Future<void> requestBackgroundUse() async {
    requests++;
    allowed = grantsRequests;
  }
}

class _DisconnectedSpotifyAuthService implements SpotifyConnection {
  @override
  Future<bool> hasConnection() async => false;

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}
}

class _ConnectedSpotifyAuthService implements SpotifyConnection {
  bool disconnected = false;

  @override
  Future<bool> hasConnection() async => true;

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {
    disconnected = true;
  }
}

class _FailingDisconnectSpotifyAuthService
    extends _ConnectedSpotifyAuthService {
  @override
  Future<void> disconnect() async {
    throw StateError('native disconnect failed');
  }
}

class _PartiallyDisconnectedSpotifyAuthService
    extends _ConnectedSpotifyAuthService {
  @override
  Future<bool> hasConnection() async => !disconnected;

  @override
  Future<void> disconnect() async {
    disconnected = true;
    throw StateError('native cleanup failed');
  }
}

class _PendingDisconnectSpotifyAuthService
    extends _ConnectedSpotifyAuthService {
  final disconnectCompleter = Completer<void>();

  @override
  Future<void> disconnect() => disconnectCompleter.future;
}
