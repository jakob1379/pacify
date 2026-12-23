import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pacify/features/spotify/data/services/spotify_auth_service.dart';
import 'package:pacify/ui/controls.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/headline_poster.dart';
import 'package:pacify/ui/pacify_theme.dart';

const spotifyConnectionTimeout = Duration(minutes: 6);
const spotifyCancellationTimeout = Duration(seconds: 10);

class SpotifyOnboardingPage extends StatefulWidget {
  const SpotifyOnboardingPage({
    super.key,
    required this.connect,
    required this.onConnected,
    this.onSkip,
    this.cancelConnect,
    this.checkInternetConnection,
  });

  final Future<void> Function() connect;
  final VoidCallback onConnected;
  final VoidCallback? onSkip;
  final Future<void> Function()? cancelConnect;
  final Future<bool> Function()? checkInternetConnection;

  @override
  State<SpotifyOnboardingPage> createState() => _SpotifyOnboardingPageState();
}

class _SpotifyOnboardingPageState extends State<SpotifyOnboardingPage>
    with WidgetsBindingObserver {
  bool _isConnecting = false;
  bool? _hasInternet;
  String? _error;
  int _connectionAttempt = 0;
  Future<void>? _pendingConnection;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.checkInternetConnection == null) {
      _hasInternet = true;
    } else {
      unawaited(_refreshInternetConnection());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshInternetConnection());
    }
  }

  Future<void> _refreshInternetConnection() async {
    final checkInternetConnection = widget.checkInternetConnection;
    if (checkInternetConnection == null) return;

    final hasInternet = await checkInternetConnection();
    if (!mounted) return;
    setState(() => _hasInternet = hasInternet);
  }

  Future<void> _connect() async {
    if (_isConnecting || _hasInternet != true) return;

    final attempt = ++_connectionAttempt;
    setState(() {
      _isConnecting = true;
      _error = null;
    });

    Future<void>? connection;
    try {
      connection = _pendingConnection ??= widget.connect();
      await connection.timeout(spotifyConnectionTimeout);
      _clearPendingConnection(connection);
      if (mounted) {
        setState(() => _isConnecting = false);
      }
      _reportConnected();
    } catch (error) {
      final timedOut = error is TimeoutException;
      var cancelled = false;
      if (timedOut && connection != null && widget.cancelConnect != null) {
        try {
          await widget.cancelConnect!().timeout(spotifyCancellationTimeout);
          cancelled = true;
        } catch (_) {
          // The connection future still determines whether a retry can proceed.
        }
        if (cancelled) {
          _clearPendingConnection(connection);
        }
      } else if (!timedOut && connection != null) {
        _clearPendingConnection(connection);
      }
      if (timedOut && connection != null && !cancelled) {
        unawaited(_completeLateConnection(connection, attempt));
      }
      if (!mounted) return;
      setState(() {
        _isConnecting = false;
        _error = error is SpotifyAuthException
            ? error.message
            : 'Pacify could not connect to Spotify. Please try again.';
      });
    }
  }

  Future<void> _completeLateConnection(
    Future<void> connection,
    int attempt,
  ) async {
    try {
      await connection;
    } catch (_) {
      _clearPendingConnection(connection);
      return;
    }
    _clearPendingConnection(connection);
    if (attempt == _connectionAttempt) _reportConnected();
  }

  void _reportConnected() {
    // The owner validates its own lifecycle; success must survive this page
    // being replaced while external authorization is completing.
    widget.onConnected();
  }

  void _clearPendingConnection(Future<void> connection) {
    if (identical(_pendingConnection, connection)) {
      _pendingConnection = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final actions = _Actions(
      isConnecting: _isConnecting,
      isOffline: _hasInternet == false,
      error: _error,
      onConnect: _hasInternet == true && !_isConnecting ? _connect : null,
      onSkip: widget.onSkip,
    );
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth > constraints.maxHeight &&
              constraints.maxWidth >= 560;
          final isCompact = constraints.maxHeight < 640;
          final pinsActions = MediaQuery.textScalerOf(context).scale(10) < 14;
          final poster = HeadlinePoster(
            mode: _isConnecting
                ? RunnerMode.onboardingConnecting
                : _hasInternet == false
                    ? RunnerMode.onboardingOffline
                    : _error != null
                        ? RunnerMode.onboardingFailed
                        : RunnerMode.onboardingReady,
            bar: const _Wordmark(),
            headline: 'Music that keeps up with your feet',
            isWide: isWide,
            isCompact: isCompact,
          );
          if (isWide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 11, child: poster),
                Expanded(
                  flex: 13,
                  child: SafeArea(
                    left: false,
                    child: pinsActions
                        ? Column(
                            children: [
                              const Expanded(
                                child: SingleChildScrollView(child: _Story()),
                              ),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: constraints.maxHeight * 0.75,
                                ),
                                child: SingleChildScrollView(child: actions),
                              ),
                            ],
                          )
                        : SingleChildScrollView(
                            child: Column(children: [const _Story(), actions]),
                          ),
                  ),
                ),
              ],
            );
          }
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      SizedBox(
                        height:
                            (constraints.maxHeight * (isCompact ? 0.34 : 0.43))
                                .clamp(186, 400),
                        child: poster,
                      ),
                      const _Story(),
                      if (!pinsActions) SafeArea(top: false, child: actions),
                    ],
                  ),
                ),
              ),
              if (pinsActions) SafeArea(top: false, child: actions),
            ],
          );
        },
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Text(
        'Pacify',
        textScaler:
            MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.35),
        style: pacifyText(
          20,
          weight: 800,
          width: 122,
          height: 1.1,
          color: PacifyPalette.of(context).posterInk,
        ),
      ),
    );
  }
}

class _Story extends StatelessWidget {
  const _Story();

  @override
  Widget build(BuildContext context) {
    final body = pacifyText(
      16.5,
      weight: 470,
      width: 96,
      height: 1.42,
      color: PacifyPalette.of(context).ink,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Pacify senses your steps through your phone and measures your '
            'pace, even in the background while you focus on the run.',
            style: body,
          ),
          const SizedBox(height: 12),
          Text(
            'Connect Spotify and Pacify will choose music that fits your '
            'cadence.',
            style: body,
          ),
          const SizedBox(height: 14),
          const PasswordNote(
            'Your password stays with Spotify. Pacify asks only to see and '
            'control playback. Pace-matched playback will need Spotify '
            'Premium.',
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.isConnecting,
    required this.isOffline,
    this.error,
    this.onConnect,
    this.onSkip,
  });

  final bool isConnecting;
  final bool isOffline;
  final String? error;
  final VoidCallback? onConnect;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    final notices = [
      if (isConnecting)
        const _Notice(
          icon: Icons.open_in_new_rounded,
          text: 'Finish signing in with Spotify, then come back here.',
          isProblem: false,
        )
      else ...[
        if (error != null)
          _Notice(icon: Icons.error_rounded, text: error, isProblem: true),
        if (isOffline)
          const _Notice(
            icon: Icons.wifi_off_rounded,
            text: 'You’re offline. Connect to the internet to link Spotify.',
            isProblem: true,
          ),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final notice in notices) ...[
            notice,
            const SizedBox(height: 12),
          ],
          PacifyButton(
            label: isConnecting ? 'Connecting…' : 'Connect Spotify',
            semanticLabel: isConnecting
                ? 'Connecting to Spotify'
                : isOffline
                    ? 'Connect Spotify, unavailable while offline'
                    : null,
            icon: Icons.music_note_rounded,
            loading: isConnecting,
            onPressed: onConnect,
          ),
          if (onSkip != null) ...[
            const SizedBox(height: 10),
            PacifyButton(
              label: 'Continue without Spotify',
              tone: ButtonTone.quiet,
              minHeight: 52,
              fontSize: 16,
              onPressed: isConnecting ? null : onSkip,
            ),
          ],
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    required this.isProblem,
  });

  final IconData icon;
  final String text;
  final bool isProblem;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    final ink = isProblem ? palette.alertInk : palette.ink;
    return Semantics(
      liveRegion: true,
      child: Container(
        decoration: BoxDecoration(
          color: isProblem ? palette.alertBg : palette.quietBg,
          border: Border(
            left: BorderSide(
              color: isProblem ? palette.terracotta : palette.green,
              width: 4,
            ),
          ),
        ),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, size: 24, color: ink),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: pacifyText(
                  15,
                  weight: 560,
                  width: 96,
                  height: 1.32,
                  color: ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
