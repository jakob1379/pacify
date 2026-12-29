import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pacify/features/cadence_detector/data/services/foreground_service.dart';
import 'package:pacify/ui/controls.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/headline_poster.dart';
import 'package:pacify/ui/pacify_theme.dart';
import 'package:pacify/ui/page_header.dart';

const spotifyDisconnectTimeout = Duration(seconds: 15);

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.disconnectSpotify,
    this.isConnected = true,
    this.connectSpotify,
    this.trackingService = const TrackingServiceController(),
  });

  final AsyncCallback disconnectSpotify;
  final bool isConnected;
  final VoidCallback? connectSpotify;
  final TrackingServiceController trackingService;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  late final AppLifecycleListener _lifecycleListener;
  bool _isDisconnecting = false;
  bool? _canRunInBackground;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _checkBackgroundUse);
    _checkBackgroundUse();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  Future<void> _checkBackgroundUse() async {
    final canRunInBackground =
        await widget.trackingService.canRunInBackground();
    if (!mounted) return;
    if (_canRunInBackground == false && canRunInBackground == true) {
      _messengerKey.currentState?.clearSnackBars();
    }
    setState(() => _canRunInBackground = canRunInBackground);
  }

  Future<void> _allowBackgroundUse() async {
    await widget.trackingService.requestBackgroundUse();
    await _checkBackgroundUse();
    if (!mounted || _canRunInBackground != false) return;
    _messengerKey.currentState?.showSnackBar(
      const SnackBar(
        content: Text(
          'Battery optimization is still on. You can change it in the '
          'battery settings of your phone.',
        ),
      ),
    );
  }

  Future<void> _confirmDisconnect() async {
    final shouldDisconnect = await showDialog<bool>(
      context: context,
      builder: (context) => const _DisconnectDialog(),
    );

    if (shouldDisconnect != true || !mounted) return;

    setState(() => _isDisconnecting = true);
    Future<void>? disconnect;
    try {
      disconnect = widget.disconnectSpotify();
      await disconnect.timeout(spotifyDisconnectTimeout);
      if (mounted) _closeSettings();
    } catch (error) {
      if (error is TimeoutException && disconnect != null) {
        unawaited(_completeLateDisconnect(disconnect));
      }
      if (!mounted) return;
      setState(() => _isDisconnecting = false);
      _messengerKey.currentState?.showSnackBar(
        const SnackBar(
          content:
              Text('Pacify could not disconnect Spotify. Please try again.'),
        ),
      );
    }
  }

  Future<void> _completeLateDisconnect(Future<void> disconnect) async {
    try {
      await disconnect;
    } catch (_) {
      return;
    }
    if (mounted) _closeSettings();
  }

  void _closeSettings() {
    final settingsRoute = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    if (settingsRoute == null) {
      navigator.pop();
      return;
    }
    if (settingsRoute.isCurrent) {
      navigator.pop();
      return;
    }
    navigator.popUntil((route) => identical(route, settingsRoute));
    navigator.removeRoute(settingsRoute);
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = widget.isConnected;
    final connectSpotify = widget.connectSpotify;
    final palette = PacifyPalette.of(context);

    final details = Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_canRunInBackground case final canRunInBackground?) ...[
            _BatteryStatus(
              canRunInBackground: canRunInBackground,
              allow: _allowBackgroundUse,
            ),
            const SizedBox(height: 28),
          ],
          Text(
            isConnected
                ? 'Pacify can see and control playback. It will choose music '
                    'that fits your cadence, which will need Spotify Premium.'
                : 'Pacify still measures your pace. Connect Spotify and it '
                    'will choose music that fits your cadence. That will need '
                    'Spotify Premium.',
            style: pacifyText(
              16.5,
              weight: 470,
              width: 96,
              height: 1.42,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 14),
          const PasswordNote('Your password stays with Spotify.'),
          const SizedBox(height: 24),
          if (isConnected)
            PacifyButton(
              label: _isDisconnecting ? 'Disconnecting…' : 'Disconnect Spotify',
              icon: Icons.link_off_rounded,
              loading: _isDisconnecting,
              tone: ButtonTone.quiet,
              minHeight: 56,
              fontSize: 18,
              onPressed: _isDisconnecting ? null : _confirmDisconnect,
            )
          else
            PacifyButton(
              label: 'Connect Spotify',
              icon: Icons.music_note_rounded,
              onPressed: connectSpotify == null
                  ? null
                  : () {
                      _closeSettings();
                      connectSpotify();
                    },
            ),
        ],
      ),
    );

    return ScaffoldMessenger(
      key: _messengerKey,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > constraints.maxHeight &&
                constraints.maxWidth >= 560;
            final isCompact = constraints.maxHeight < 640;
            final poster = HeadlinePoster(
              mode: isConnected
                  ? RunnerMode.settingsConnected
                  : RunnerMode.settingsDisconnected,
              bar: const PageHeader('Settings'),
              headline: isConnected
                  ? 'Spotify is connected'
                  : 'Spotify is not connected',
              icon: isConnected
                  ? Icons.check_circle_rounded
                  : Icons.link_off_rounded,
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
                      child: SingleChildScrollView(child: details),
                    ),
                  ),
                ],
              );
            }
            return SingleChildScrollView(
              child: Column(
                children: [
                  SizedBox(
                    height: (constraints.maxHeight * (isCompact ? 0.42 : 0.48))
                        .clamp(220, 440),
                    child: poster,
                  ),
                  SafeArea(top: false, child: details),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _BatteryStatus extends StatelessWidget {
  const _BatteryStatus({required this.canRunInBackground, required this.allow});

  final bool canRunInBackground;
  final VoidCallback allow;

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              canRunInBackground
                  ? Icons.check_circle_rounded
                  : Icons.error_rounded,
              size: 28,
              color: canRunInBackground ? palette.green : palette.terracotta,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                canRunInBackground
                    ? 'Battery optimization is off for Pacify.'
                    : 'Battery optimization is on. Your phone can close '
                        'Pacify during a run.',
                style: pacifyText(
                  17,
                  weight: 600,
                  height: 1.25,
                  color: palette.ink,
                ),
              ),
            ),
          ],
        ),
        if (!canRunInBackground) ...[
          const SizedBox(height: 16),
          PacifyButton(label: 'Allow background use', onPressed: allow),
        ],
      ],
    );
  }
}

class _DisconnectDialog extends StatelessWidget {
  const _DisconnectDialog();

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return Dialog(
      backgroundColor: palette.dock,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 28, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Semantics(
                namesRoute: true,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: Text(
                    'Disconnect Spotify?',
                    style: pacifyText(
                      24,
                      weight: 820,
                      width: 84,
                      height: 1.1,
                      color: palette.ink,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                'Pacify will stop using your Spotify account. You can '
                'reconnect at any time.',
                style: pacifyText(16, height: 1.42, color: palette.mutedInk),
              ),
            ),
            const SizedBox(height: 24),
            Column(
              children: [
                PacifyButton(
                  label: 'Disconnect',
                  tone: ButtonTone.stop,
                  minHeight: 54,
                  fontSize: 18,
                  onPressed: () => Navigator.of(context).pop(true),
                ),
                const SizedBox(height: 10),
                PacifyButton(
                  label: 'Stay connected',
                  tone: ButtonTone.quiet,
                  minHeight: 50,
                  fontSize: 17,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
