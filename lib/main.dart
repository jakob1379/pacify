import 'package:flutter/material.dart';
import 'package:pacify/features/cadence_detector/data/services/foreground_service.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_page.dart';
import 'package:pacify/features/settings/presentation/pages/settings_page.dart';
import 'package:pacify/features/spotify/data/services/spotify_auth_service.dart';
import 'package:pacify/features/spotify/presentation/pages/spotify_onboarding_page.dart';
import 'package:pacify/ui/pacify_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  initializeForegroundService();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.spotifyAuthService});

  final SpotifyConnection? spotifyAuthService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pacify',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: pacifyTheme(Brightness.light),
      darkTheme: pacifyTheme(Brightness.dark),
      home: _SpotifyGate(authService: spotifyAuthService),
    );
  }
}

class _SpotifyGate extends StatefulWidget {
  const _SpotifyGate({this.authService});

  final SpotifyConnection? authService;

  @override
  State<_SpotifyGate> createState() => _SpotifyGateState();
}

class _SpotifyGateState extends State<_SpotifyGate> {
  late final SpotifyConnection _authService =
      widget.authService ?? SpotifyAuthService();
  bool? _isConnected;
  bool _skippedOnboarding = false;

  @override
  void initState() {
    super.initState();
    _restoreConnection();
  }

  Future<void> _restoreConnection() async {
    var isConnected = false;
    try {
      isConnected = await _authService.hasConnection();
    } catch (_) {
      // A storage failure should not prevent the user from retrying sign-in.
    }
    if (mounted) {
      setState(() => _isConnected = isConnected);
    }
  }

  Future<void> _disconnect() async {
    await _authService.disconnect();
    if (mounted) {
      setState(() {
        _isConnected = false;
        _skippedOnboarding = false;
      });
    }
  }

  void _openSpotifyOnboarding() {
    if (mounted) {
      setState(() {
        _isConnected = false;
        _skippedOnboarding = false;
      });
    }
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => SettingsPage(
          isConnected: _isConnected == true,
          disconnectSpotify: _disconnect,
          connectSpotify: _openSpotifyOnboarding,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isConnected == null) {
      return const _AppLoadingView();
    }
    if (_isConnected! || _skippedOnboarding) {
      return CadencePage(onOpenSettings: _openSettings);
    }
    return SpotifyOnboardingPage(
      connect: _authService.connect,
      cancelConnect: _authService.disconnect,
      checkInternetConnection: hasInternetConnection,
      onConnected: () {
        if (mounted) {
          setState(() {
            _isConnected = true;
            _skippedOnboarding = false;
          });
        }
      },
      onSkip: () {
        if (mounted) setState(() => _skippedOnboarding = true);
      },
    );
  }
}

class _AppLoadingView extends StatelessWidget {
  const _AppLoadingView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Semantics(
            label: 'Loading Pacify',
            liveRegion: true,
            excludeSemantics: true,
            child: CircularProgressIndicator(),
          ),
        ),
      ),
    );
  }
}
