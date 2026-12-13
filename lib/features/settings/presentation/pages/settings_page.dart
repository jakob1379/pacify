import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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
    final colors = Theme.of(context).colorScheme;
    final shouldDisconnect = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Disconnect Spotify?'),
        content: const Text(
          'Pacify will stop using your Spotify account. '
          'You can reconnect at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: colors.error,
              foregroundColor: colors.onError,
            ),
            child: const Text('Disconnect'),
          ),
        ],
      ),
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
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return ScaffoldMessenger(
      key: _messengerKey,
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Connections',
                            style: textTheme.titleSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.music_note_outlined,
                                    color: colors.primary,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Spotify',
                                          style:
                                              textTheme.titleMedium?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          widget.isConnected
                                              ? 'Connected'
                                              : 'Not connected',
                                          style: textTheme.bodyMedium?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              if (widget.isConnected)
                                OutlinedButton.icon(
                                  onPressed: _isDisconnecting
                                      ? null
                                      : _confirmDisconnect,
                                  icon: _isDisconnecting
                                      ? const SizedBox.square(
                                          dimension: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.link_off),
                                  label: Text(
                                    _isDisconnecting
                                        ? 'Disconnecting…'
                                        : 'Disconnect Spotify',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: colors.error,
                                    minimumSize: const Size(0, 48),
                                    side: BorderSide(color: colors.outline),
                                  ),
                                )
                              else
                                FilledButton.icon(
                                  onPressed: widget.connectSpotify == null
                                      ? null
                                      : () {
                                          _closeSettings();
                                          widget.connectSpotify!();
                                        },
                                  icon: const Icon(Icons.music_note),
                                  label: const Text('Connect Spotify'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
