import 'dart:async';

import 'package:flutter/material.dart';
import 'package:pacify/features/spotify/data/services/spotify_auth_service.dart';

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
    setState(() {
      _hasInternet = hasInternet;
      if (!hasInternet) _error = null;
    });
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
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isOffline = _hasInternet == false;
    final canConnect = _hasInternet == true && !_isConnecting;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 360 ? 16.0 : 24.0;
            final verticalPadding = constraints.maxHeight < 500 ? 16.0 : 28.0;

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Pacify',
                        style: textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Icon(
                            Icons.graphic_eq,
                            size: 38,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text(
                        'Music that keeps up.',
                        style: textTheme.displaySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.05,
                          letterSpacing: -1,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Pacify measures your running pace and will use it to '
                        'play Spotify music at the right tempo.',
                        style: textTheme.bodyLarge?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 28),
                      const _Benefit(
                        icon: Icons.directions_run,
                        title: 'Measure your pace',
                        description:
                            'Your phone senses your steps while you run.',
                      ),
                      const SizedBox(height: 20),
                      const _Benefit(
                        icon: Icons.music_note,
                        title: 'Match the music',
                        description:
                            'Pacify will choose Spotify music that fits your cadence.',
                      ),
                      const SizedBox(height: 20),
                      const _Benefit(
                        icon: Icons.phone_android,
                        title: 'Keep moving',
                        description:
                            'The app works in the background, so you can focus on the run.',
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 28),
                        Semantics(
                          liveRegion: true,
                          label: 'Spotify connection error: $_error',
                          excludeSemantics: true,
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colors.errorContainer,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: colors.onErrorContainer,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: textTheme.bodyMedium?.copyWith(
                                      color: colors.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 32),
                      if (isOffline) ...[
                        Semantics(
                          label:
                              'No internet connection. Connect to the internet '
                              'to continue.',
                          liveRegion: true,
                          excludeSemantics: true,
                          child: Row(
                            children: [
                              Icon(
                                Icons.wifi_off,
                                color: colors.onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'No internet connection. Connect to the '
                                  'internet to continue.',
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Semantics(
                        label: isOffline
                            ? 'Connect Spotify unavailable. No internet connection'
                            : _isConnecting
                                ? 'Connecting to Spotify'
                                : 'Connect Spotify',
                        button: true,
                        enabled: canConnect,
                        liveRegion: _isConnecting,
                        onTap: canConnect ? _connect : null,
                        excludeSemantics: true,
                        child: FilledButton.icon(
                          onPressed: canConnect ? _connect : null,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(56),
                            backgroundColor: const Color(0xFF1ED760),
                            foregroundColor: const Color(0xFF052E16),
                            disabledBackgroundColor:
                                colors.surfaceContainerHigh,
                            disabledForegroundColor: colors.onSurfaceVariant,
                          ),
                          icon: _isConnecting
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Icon(Icons.music_note),
                          label: Text(
                            _isConnecting
                                ? 'Complete sign-in with Spotify'
                                : 'Connect Spotify',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      if (widget.onSkip != null) ...[
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: _isConnecting ? null : widget.onSkip,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            side: BorderSide(color: colors.outline),
                          ),
                          child: const Text(
                            'Continue without Spotify',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.lock_outline,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Your password stays with Spotify. Pacify asks '
                              'only to see and control playback. Spotify Premium '
                              'will be required for pace-matched playback.',
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: colors.primary),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
