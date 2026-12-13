import 'package:flutter/material.dart';
import 'package:pacify/features/cadence_detector/data/services/foreground_service.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_page.dart';
import 'package:pacify/features/settings/presentation/pages/settings_page.dart';
import 'package:pacify/features/spotify/data/services/spotify_auth_service.dart';
import 'package:pacify/features/spotify/presentation/pages/spotify_onboarding_page.dart';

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
      theme: _pacifyTheme(Brightness.light),
      darkTheme: _pacifyTheme(Brightness.dark),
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

ThemeData _pacifyTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final background = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0891B2),
    brightness: brightness,
  ).copyWith(
    primary: isDark ? const Color(0xFF22D3EE) : const Color(0xFF0E7490),
    onPrimary: isDark ? const Color(0xFF083344) : Colors.white,
    primaryContainer:
        isDark ? const Color(0xFF164E63) : const Color(0xFFCFFAFE),
    onPrimaryContainer:
        isDark ? const Color(0xFFCFFAFE) : const Color(0xFF164E63),
    secondary: isDark ? const Color(0xFFFBBF24) : const Color(0xFFA16207),
    onSecondary: isDark ? const Color(0xFF422006) : Colors.white,
    secondaryContainer:
        isDark ? const Color(0xFF78350F) : const Color(0xFFFEF3C7),
    onSecondaryContainer:
        isDark ? const Color(0xFFFEF3C7) : const Color(0xFF78350F),
    tertiary: isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D),
    onTertiary: isDark ? const Color(0xFF052E16) : Colors.white,
    tertiaryContainer:
        isDark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7),
    onTertiaryContainer:
        isDark ? const Color(0xFFDCFCE7) : const Color(0xFF14532D),
    surface: isDark ? const Color(0xFF111827) : Colors.white,
    onSurface: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
    onSurfaceVariant:
        isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
    surfaceContainerLowest: isDark ? const Color(0xFF0B1220) : Colors.white,
    surfaceContainerLow:
        isDark ? const Color(0xFF111827) : const Color(0xFFF8FAFC),
    surfaceContainer:
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0),
    surfaceContainerHigh:
        isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
    surfaceContainerHighest:
        isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8),
    outline: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
    outlineVariant: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
    error: isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C),
    onError: isDark ? const Color(0xFF450A0A) : Colors.white,
    errorContainer: isDark ? const Color(0xFF7F1D1D) : const Color(0xFFFEE2E2),
    onErrorContainer:
        isDark ? const Color(0xFFFEE2E2) : const Color(0xFF7F1D1D),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    canvasColor: background,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: scheme.surface,
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: scheme.primary,
      linearTrackColor: scheme.surfaceContainerHighest,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 0,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: scheme.onSurface,
        minimumSize: const Size(48, 48),
      ),
    ),
  );
}
