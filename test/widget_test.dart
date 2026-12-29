import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:pacify/features/cadence_detector/presentation/bloc/cadence_bloc.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/cadence_page.dart';
import 'package:pacify/main.dart';
import 'package:pacify/ui/controls.dart';
import 'package:pacify/ui/gait.dart';
import 'package:pacify/ui/pacify_theme.dart';
import 'package:pacify/ui/runner.dart';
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

  Future<void> pumpDashboard(
    WidgetTester tester,
    CadenceState state, {
    VoidCallback? onToggleTracking,
    Brightness brightness = Brightness.light,
  }) =>
      tester.pumpWidget(
        MaterialApp(
          theme: pacifyTheme(brightness),
          home: CadenceDashboard(
            state: state,
            onOpenSettings: () {},
            onToggleTracking: onToggleTracking ?? () {},
          ),
        ),
      );

  testWidgets('shows the pace and what the detector is doing', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpDashboard(tester, samplingState);
      expect(find.text('152'), findsWidgets);
      expect(find.text('steps per minute'), findsOneWidget);
      expect(find.text('Measuring now'), findsOneWidget);
      expect(
        find.bySemanticsLabel(
          '152 steps per minute. Measuring now. Strong signal.',
        ),
        findsOneWidget,
      );

      await pumpDashboard(
        tester,
        const CadenceLoaded(147.6, confidence: 0.2, currentState: 'paused'),
      );
      expect(find.text('148'), findsWidgets);
      expect(find.text('Holding this pace'), findsOneWidget);
      expect(find.text('Good signal, next check soon'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('keeps showing a pace measured with a weak signal', (
    tester,
  ) async {
    await pumpDashboard(tester, const CadenceLoaded(158, confidence: 0.11));

    expect(find.text('158'), findsWidgets);
    expect(find.text('Weak signal, hold the phone snug'), findsOneWidget);
  });

  testWidgets('low-confidence samples do not report a pace', (tester) async {
    await pumpDashboard(tester, const CadenceLoaded(199, confidence: 0.09));

    expect(find.text('199'), findsNothing);
    expect(find.text('steps per minute'), findsNothing);
    expect(find.text('No steady pace yet'), findsOneWidget);
  });

  testWidgets('only the button stops a run, but the feet can start one', (
    tester,
  ) async {
    var toggles = 0;
    await pumpDashboard(
      tester,
      samplingState,
      onToggleTracking: () => toggles++,
    );
    await tester.tap(find.text('152').last);
    expect(toggles, 0);
    await tester.tap(find.text('Stop'));
    expect(toggles, 1);

    await pumpDashboard(
      tester,
      stoppedState,
      onToggleTracking: () => toggles++,
    );
    expect(find.text('Showing your last pace'), findsOneWidget);
    await tester.tap(find.text('152').last);
    expect(toggles, 2);
    await tester.tap(find.text('Start'));
    expect(toggles, 3);
  });

  testWidgets('tracking can be stopped before the first reading and restarted',
      (
    tester,
  ) async {
    final bloc = _TestCadenceBloc(CadenceLoading());
    addTearDown(bloc.close);
    await tester.pumpWidget(MaterialApp(home: CadencePage(bloc: bloc)));
    expect(find.text('Listening for your steps'), findsOneWidget);

    await tester.tap(find.text('Stop'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Press start, then run'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Listening for your steps'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('a failed start can be tried again', (tester) async {
    final bloc = _TestCadenceBloc(const CadenceError('No motion sensor'));
    addTearDown(bloc.close);
    await tester.pumpWidget(MaterialApp(home: CadencePage(bloc: bloc)));
    expect(find.text('No motion sensor'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Listening for your steps'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('announces a tracking failure but not every pace', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await pumpDashboard(tester, const CadenceError('No motion sensor'));
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('No motion sensor'))),
        containsSemantics(isLiveRegion: true),
      );

      await pumpDashboard(tester, samplingState);
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^152 steps'))),
        containsSemantics(isLiveRegion: false),
      );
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
          child:
              CadenceDashboard(state: samplingState, onToggleTracking: () {}),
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
  });

  testWidgets('tracker text is readable in light and dark', (tester) async {
    for (final brightness in Brightness.values) {
      for (final state in [
        samplingState,
        stoppedState,
        const CadenceError('Unable to start cadence detection'),
      ]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpDashboard(tester, state, brightness: brightness);
        await tester.pump(const Duration(seconds: 1));

        final palette = pacifyTheme(brightness).extension<PacifyPalette>()!;
        final label = tester.widget<Text>(
          find.descendant(
            of: find.byType(PacifyButton),
            matching: find.byType(Text),
          ),
        );
        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          final color = text.style!.color;
          if (text == label || color == null) continue;
          for (final ground in [palette.posterField, palette.dock]) {
            expect(
              _contrast(color, ground),
              greaterThanOrEqualTo(4.5),
              reason: '"${text.data}" in $brightness',
            );
          }
        }
      }
    }
  });

  testWidgets('every tracker state fits small, wide and large-text screens', (
    tester,
  ) async {
    final font = FontLoader('Anybody')
      ..addFont(rootBundle.load('assets/fonts/Anybody.ttf'));
    await font.load();
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.devicePixelRatio = 1;

    for (final (size, textScale) in [
      (const Size(411, 914), 1.0),
      (const Size(320, 568), 2.0),
      (const Size(568, 320), 2.0),
      (const Size(411, 380), 1.0),
      (const Size(320, 320), 1.0),
      (const Size(380, 400), 1.0),
      (const Size(360, 480), 1.0),
    ]) {
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 24);
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      for (final state in [
        CadenceLoading(),
        samplingState,
        stoppedState,
        const CadenceLoaded(0),
        const CadenceLoaded(158, confidence: 0.11),
        const CadenceError('Unable to start cadence detection'),
      ]) {
        await pumpDashboard(tester, state);
        await tester.pump(const Duration(seconds: 1));

        expect(tester.takeException(), isNull, reason: '$state at $size');
        final label = tester.renderObject<RenderParagraph>(
          find.descendant(
            of: find.byType(PacifyButton),
            matching: find.byType(Text),
          ),
        );
        final lines = label
            .getBoxesForSelection(
              TextSelection(
                baseOffset: 0,
                extentOffset: label.text.toPlainText().length,
              ),
            )
            .map((box) => box.top)
            .toSet();
        expect(lines, hasLength(1), reason: '$state at $size');
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      }
    }
  });

  testWidgets('the still runner follows a new pace with reduced motion', (
    tester,
  ) async {
    Future<ui.Image> runnerAt(double pace, {required Key key}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: RunnerStage(
              key: key,
              mode: RunnerMode.running,
              stepsPerMinute: pace,
            ),
          ),
        ),
      );
      return captureImage(tester.element(find.byType(RunnerStage)));
    }

    await runnerAt(110, key: const Key('updated'));
    final updated = await runnerAt(180, key: const Key('updated'));
    final fresh = await runnerAt(180, key: const Key('fresh'));

    await expectLater(updated, matchesReferenceImage(fresh));
  });
}

double _contrast(Color a, Color b) {
  final [dark, light] = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (light + 0.05) / (dark + 0.05);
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
