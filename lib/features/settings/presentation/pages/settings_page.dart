import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pacify/ui/feet.dart';
import 'package:pacify/ui/lace.dart';
import 'package:pacify/ui/pacify_theme.dart';
import 'package:pacify/ui/page_header.dart';

const spotifyDisconnectTimeout = Duration(seconds: 15);

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.disconnectSpotify,
    this.isConnected = true,
    this.connectSpotify,
  });

  final AsyncCallback disconnectSpotify;
  final bool isConnected;
  final VoidCallback? connectSpotify;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  bool _isDisconnecting = false;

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
    final body = gabarito(18, height: 1.35, color: palette.softInk);

    final field = ColoredBox(
      color: palette.field,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ExcludeSemantics(
          child: Feet(
            pose: const FeetPose(),
            rightIsOutline: !isConnected,
            colors: FeetColors.field(palette),
          ),
        ),
      ),
    );

    final details = Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.4,
            child: Text(
              isConnected ? 'Spotify is connected' : 'Spotify is not connected',
              style:
                  gabarito(34, weight: 800, height: 1.05, color: palette.ink),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isConnected
                ? 'Pacify can see and control playback. It will choose music '
                    'that fits your cadence, which will need Spotify Premium.'
                : 'Pacify still measures your pace. Connect Spotify and it '
                    'will choose music that fits your cadence. That will need '
                    'Spotify Premium.',
            style: body,
          ),
          const SizedBox(height: 12),
          Text('Your password stays with Spotify.', style: body),
          const SizedBox(height: 24),
          if (isConnected)
            LaceButton(
              label: _isDisconnecting ? 'Disconnecting…' : 'Disconnect Spotify',
              tone: LaceTone.quiet,
              onPressed: _isDisconnecting ? null : _confirmDisconnect,
            )
          else
            LaceButton(
              label: 'Connect Spotify',
              minHeight: 68,
              textSize: 22,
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
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth > constraints.maxHeight) {
                return Row(
                  children: [
                    Expanded(flex: 2, child: field),
                    Expanded(
                      flex: 3,
                      child: SingleChildScrollView(
                        child: Column(
                            children: [const PageHeader('Settings'), details]),
                      ),
                    ),
                  ],
                );
              }
              return SingleChildScrollView(
                child: Column(
                  children: [
                    const PageHeader('Settings'),
                    SizedBox(
                        height: constraints.maxHeight *
                            (constraints.maxHeight < 700 ? 0.26 : 0.36),
                        child: field),
                    details,
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DisconnectDialog extends StatelessWidget {
  const _DisconnectDialog();

  @override
  Widget build(BuildContext context) {
    final palette = PacifyPalette.of(context);
    return Dialog(
      backgroundColor: palette.ground,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(40)),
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
                    style: gabarito(
                      28,
                      weight: 800,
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
                style: gabarito(18, color: palette.softInk),
              ),
            ),
            const SizedBox(height: 24),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: Column(
                children: [
                  LaceButton(
                    label: 'Disconnect',
                    tone: LaceTone.stop,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                  const SizedBox(height: 10),
                  LaceButton(
                    label: 'Stay connected',
                    tone: LaceTone.quiet,
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
