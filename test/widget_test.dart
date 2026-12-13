import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:pacify/features/cadence_detector/presentation/bloc/cadence_bloc.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_page.dart';
import 'package:pacify/main.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  const samplingState = CadenceLoaded(
    152.4,
    rawBpm: 151.1,
    uncertainty: 0.84,
    confidence: 0.72,
    currentState: 'sampling',
  );
  const stoppedState = CadenceLoaded(
    152.4,
    confidence: 0.72,
    currentState: 'stopped',
  );

  testWidgets('sampling dashboard prioritizes pace and monitoring status', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CadenceDashboard(state: samplingState)),
        ),
      );

      expect(find.text('Pacify'), findsOneWidget);
      expect(find.text('Measuring now'), findsOneWidget);
      expect(find.text('152'), findsOneWidget);
      expect(find.text('BPM'), findsOneWidget);
      expect(find.text('Confidence'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Monitoring phase: Measuring now'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Pace: 152 beats per minute'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('Confidence: 72 percent'), findsOneWidget);

      final progress = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(progress.value, 0.72);
      expect(find.text('Motion trace'), findsNothing);
      expect(find.text('Tune detector settings'), findsNothing);
      expect(find.text('Adaptive cadence'), findsNothing);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('paused dashboard retains pace between samples', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      const pausedState = CadenceLoaded(
        147.6,
        confidence: 0.43,
        currentState: 'paused',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CadenceDashboard(state: pausedState)),
        ),
      );

      expect(find.text('Between samples'), findsOneWidget);
      expect(find.text('Measuring now'), findsNothing);
      expect(find.text('148'), findsOneWidget);
      expect(find.text('BPM'), findsOneWidget);
      expect(find.text('43%'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Monitoring phase: Between samples'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Pace: 148 beats per minute'),
        findsOneWidget,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('pace card starts and stops tracking', (tester) async {
    final semantics = tester.ensureSemantics();
    var toggles = 0;
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CadenceDashboard(
              state: samplingState,
              onToggleTracking: () => toggles++,
            ),
          ),
        ),
      );

      expect(find.text('Tap to stop pace tracking'), findsOneWidget);
      final stopCard = find.bySemanticsLabel(
        'Pace: 152 beats per minute. Stop pace tracking',
      );
      expect(stopCard, findsOneWidget);
      final activeCardTop = tester.getTopLeft(stopCard).dy;
      await tester.tap(stopCard);
      expect(toggles, 1);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CadenceDashboard(
              state: stoppedState,
              onToggleTracking: () => toggles++,
            ),
          ),
        ),
      );

      expect(find.text('152'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('Tracking stopped'), findsNothing);
      expect(find.text('Tap to start pace tracking'), findsNothing);
      expect(
        find.bySemanticsLabel('Monitoring phase: Tracking stopped'),
        findsNothing,
      );
      expect(find.text('Start tracking'), findsOneWidget);
      final startCard = find.bySemanticsLabel(
        'Pace: 152 beats per minute. Tracking stopped. Start pace tracking',
      );
      expect(startCard, findsOneWidget);
      expect(tester.getTopLeft(startCard).dy, activeCardTop);
      final context = tester.element(startCard);
      final colors = Theme.of(context).colorScheme;
      final card = tester.widget<Material>(
        find.descendant(of: startCard, matching: find.byType(Material)).first,
      );
      expect(card.color, colors.error);
      for (final label in ['152', 'BPM', 'Start tracking']) {
        expect(
          tester.widget<Text>(find.text(label)).style?.color,
          colors.onError,
        );
      }
      expect(
        tester.widget<Icon>(find.byIcon(Icons.play_arrow)).color,
        colors.onError,
      );
      await tester.tap(startCard);
      expect(toggles, 2);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('loading pace card stops the production cadence page', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final bloc = _TestCadenceBloc(CadenceLoading());
    addTearDown(bloc.close);

    try {
      await tester.pumpWidget(MaterialApp(home: CadencePage(bloc: bloc)));
      await tester.pump();

      expect(find.text('Starting pace monitoring'), findsNothing);
      expect(find.text('Preparing the motion sensor…'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final stopCard = find.bySemanticsLabel(
        'Pace unavailable. Stop pace tracking',
      );
      expect(stopCard, findsOneWidget);
      final loadingCardTop = tester.getTopLeft(stopCard).dy;

      await tester.tap(stopCard);
      await tester.pump();
      await tester.pump();

      expect(find.text('Tracking stopped'), findsNothing);
      expect(find.text('Start tracking'), findsOneWidget);
      final startCard = find.bySemanticsLabel(
        'Pace unavailable. Tracking stopped. Start pace tracking',
      );
      expect(startCard, findsOneWidget);
      expect(tester.getTopLeft(startCard).dy, loadingCardTop);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('low-confidence samples do not report a pace', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      const stillState = CadenceLoaded(
        199,
        confidence: 0.09,
        currentState: 'sampling',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: CadenceDashboard(state: stillState)),
        ),
      );

      expect(find.text('--'), findsOneWidget);
      expect(find.text('199'), findsNothing);
      expect(find.text('9%'), findsOneWidget);
      expect(find.bySemanticsLabel('Pace unavailable'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('debug diagnostics icon opens the existing diagnostic page', (
    tester,
  ) async {
    final CadenceBloc bloc = _TestCadenceBloc(samplingState);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: bloc,
          child: const Scaffold(body: CadenceDashboard(state: samplingState)),
        ),
      ),
    );

    final diagnosticsButton = find.byTooltip('Open detector diagnostics');
    expect(diagnosticsButton, findsOneWidget);
    expect(tester.getSize(diagnosticsButton), const Size(48, 48));

    await tester.tap(diagnosticsButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    expect(find.text('Cadence Debug'), findsOneWidget);
    expect(find.text('Filtered BPM'), findsOneWidget);
    expect(find.text('152.4'), findsOneWidget);
    expect(find.text('Raw BPM'), findsOneWidget);
    expect(find.text('151.1'), findsOneWidget);
  });

  testWidgets('app provides system-controlled light and dark themes', (
    tester,
  ) async {
    final app = await _appDefinition(tester);

    expect(app.themeMode, ThemeMode.system);
    expect(app.theme?.brightness, Brightness.light);
    expect(app.darkTheme?.brightness, Brightness.dark);

    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      for (final state in [samplingState, stoppedState]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: app.theme,
            darkTheme: app.darkTheme,
            themeMode: mode,
            home: Scaffold(
              body: CadenceDashboard(
                state: state,
                onToggleTracking: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(CadenceDashboard));
        expect(
          Theme.of(context).brightness,
          mode == ThemeMode.light ? Brightness.light : Brightness.dark,
        );
        final colors = Theme.of(context).colorScheme;
        final isStopped = state.currentState == 'stopped';
        final action = find.text(
          isStopped ? 'Start tracking' : 'Tap to stop pace tracking',
        );
        final card = tester.widget<Material>(
          find.ancestor(of: action, matching: find.byType(Material)).first,
        );
        expect(card.color, isStopped ? colors.error : colors.primary);
        expect(
          tester.widget<Text>(action).style?.color,
          isStopped ? colors.onError : colors.onPrimary,
        );
        expect(find.text('152'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('dashboard avoids overflow on narrow and landscape viewports', (
    tester,
  ) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;

    for (final size in [const Size(320, 568), const Size(568, 320)]) {
      tester.view.physicalSize = size;
      for (final state in [samplingState, stoppedState]) {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: Scaffold(
              body: CadenceDashboard(
                state: state,
                onOpenSettings: () {},
                onToggleTracking: () {},
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Pacify'), findsOneWidget);
        expect(find.text('152'), findsOneWidget);
        expect(
          find.text(
            state.currentState == 'stopped'
                ? 'Start tracking'
                : 'Tap to stop pace tracking',
          ),
          findsOneWidget,
        );
        expect(
          tester.getSize(find.byTooltip('Open settings')),
          const Size(48, 48),
        );
        expect(tester.takeException(), isNull);
      }
    }
  });
}

Future<MaterialApp> _appDefinition(WidgetTester tester) async {
  late MaterialApp app;
  await tester.pumpWidget(
    Builder(
      builder: (context) {
        app = const MyApp().build(context) as MaterialApp;
        return const SizedBox.shrink();
      },
    ),
  );
  return app;
}

class _TestCadenceBloc extends CadenceBloc {
  _TestCadenceBloc(CadenceState state)
      : super(sensorService: _FakeSensorService()) {
    emit(state);
  }
}

class _FakeSensorService implements SensorService {
  @override
  Stream<AccelerometerEvent> get accelerometerStream => const Stream.empty();

  @override
  Future<void> startListening() async {}

  @override
  void stopListening() {}
}
