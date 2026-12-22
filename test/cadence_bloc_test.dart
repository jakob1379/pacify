import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacify/features/cadence_detector/data/services/foreground_service.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:pacify/features/cadence_detector/presentation/bloc/cadence_bloc.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  test('stationary sensor noise is not sent to the Kalman filter', () async {
    final sensor = _FakeSensorService();
    final bloc = CadenceBloc(sensorService: sensor);
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    expect(sensor.startListeningCalled, isTrue);
    final loaded = _nextLoaded(bloc);
    final random = Random(42);
    _emitSamples(sensor, (_) => 9.81 + (random.nextDouble() - 0.5) * 0.04);
    final state = await loaded;

    expect(state.bpm, 0);
    expect(state.rawBpm, 0);
    expect(state.confidence, lessThan(CadenceLoaded.minimumCadenceConfidence));
    expect(state.uncertainty, 5);
    expect(state.hasReliableCadence, isFalse);
  });

  test(
    'periodic movement survives stop, restart, and duplicate commands',
    () async {
      final sensor = _FakeSensorService();
      final bloc = CadenceBloc(sensorService: sensor);
      addTearDown(() async {
        await bloc.close();
        await sensor.close();
      });

      await _start(bloc);
      expect(sensor.startListeningCalled, isTrue);
      final loaded = _nextLoaded(bloc);
      final lastSampleTimestamp = _emitSamples(
        sensor,
        (index) => 9.81 + 2 * sin(2 * pi * 180 / 60 * index * 0.025),
        interval: const Duration(milliseconds: 25),
      );
      final state = await loaded;

      expect(state.rawBpm, closeTo(180, 2));
      expect(state.bpm, state.rawBpm);
      expect(
        state.confidence,
        greaterThan(CadenceLoaded.minimumCadenceConfidence),
      );
      expect(state.hasReliableCadence, isTrue);
      expect(state.currentState, 'paused');

      final resumed = bloc.stream
          .where((state) => state is CadenceLoaded)
          .cast<CadenceLoaded>()
          .firstWhere((state) => state.currentState == 'sampling');
      sensor.add(
        AccelerometerEvent(
          9.81,
          0,
          0,
          lastSampleTimestamp.add(
            Duration(
              microseconds:
                  (pauseDurationSeconds * Duration.microsecondsPerSecond)
                      .round(),
            ),
          ),
        ),
      );
      final resumedState = await resumed;

      expect(resumedState.bpm, state.bpm);
      expect(resumedState.timeSeriesData, isEmpty);

      final stopped = bloc.stream
          .where((state) => state is CadenceLoaded)
          .cast<CadenceLoaded>()
          .firstWhere((state) => state.currentState == 'stopped');
      bloc
        ..add(StopCadenceDetection())
        ..add(StopCadenceDetection());
      final stoppedState = await stopped;

      expect(stoppedState.bpm, state.bpm);
      expect(stoppedState.confidence, state.confidence);
      expect(sensor.stopListeningCalled, isTrue);

      final restarted = bloc.stream.firstWhere(
        (state) => state is CadenceLoading,
      );
      bloc
        ..add(StartCadenceDetection())
        ..add(StartCadenceDetection());
      await restarted;

      final restopped = bloc.stream.firstWhere(
        (state) => state is CadenceLoaded && state.currentState == 'stopped',
      );
      bloc.add(StopCadenceDetection());
      await restopped;

      expect(sensor.startListeningCalls, 2);
      expect(sensor.stopListeningCalls, 2);
    },
  );

  test('measures again at once when a window has no pace', () async {
    final sensor = _FakeSensorService();
    final bloc = CadenceBloc(sensorService: sensor);
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    final paces = bloc.stream
        .where((state) => state is CadenceLoaded)
        .cast<CadenceLoaded>()
        .map((state) => state.bpm)
        .take(2)
        .toList();
    _emitSamples(
      sensor,
      (index) => index < windowSize
          ? 9.81
          : 9.81 + 2 * sin(2 * pi * 100 / 60 * index * 0.02),
      count: 2 * windowSize,
    );

    expect(await paces, [0, closeTo(100, 2)]);
  });

  test('a leftover sample from before the start does not skew the pace',
      () async {
    final sensor = _FakeSensorService();
    final bloc = CadenceBloc(sensorService: sensor);
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    final loaded = _nextLoaded(bloc);
    final start = DateTime(2026);
    sensor.add(
      AccelerometerEvent(
          9.81, 0, 0, start.subtract(const Duration(seconds: 1))),
    );
    for (var index = 0; index < windowSize; index++) {
      sensor.add(
        AccelerometerEvent(
          9.81 + 2 * sin(2 * pi * 160 / 60 * index * 0.02),
          0,
          0,
          start.add(Duration(milliseconds: 20 * index)),
        ),
      );
    }

    expect((await loaded).rawBpm, closeTo(160, 2));
  });

  test('keeps the pace when the phone changes its sensor rate', () async {
    final sensor = _FakeSensorService();
    final bloc = CadenceBloc(sensorService: sensor);
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    final loaded = _nextLoaded(bloc);
    final start = DateTime.utc(2026);
    var milliseconds = 0;
    while (milliseconds <= 5200) {
      sensor.add(
        AccelerometerEvent(
          9.81 + 2 * sin(2 * pi * 110 / 60 * milliseconds / 1000),
          0,
          0,
          start.add(Duration(milliseconds: milliseconds)),
        ),
      );
      milliseconds += milliseconds < 2000 ? 20 : 10;
    }

    expect((await loaded).rawBpm, closeTo(110, 2));
  });

  test('smooths a later pace change', () async {
    final sensor = _FakeSensorService();
    final bloc = CadenceBloc(sensorService: sensor);
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    final paces = bloc.stream
        .where((state) => state is CadenceLoaded)
        .cast<CadenceLoaded>()
        .where((state) => state.currentState == 'paused')
        .map((state) => state.bpm)
        .distinct()
        .take(2)
        .toList();
    _emitSamples(
      sensor,
      (index) =>
          9.81 +
          2 * sin(2 * pi * (index < 500 ? 110 : 170) / 60 * index * 0.02),
      count: 1500,
    );

    final [first, second] = await paces;
    expect(first, closeTo(110, 2));
    expect(second, inExclusiveRange(140, 168));
  });

  test('serializes stop while sensor start is pending', () async {
    final startCompleter = Completer<void>();
    final sensor = _FakeSensorService(startCompleter: startCompleter);
    final bloc = CadenceBloc(sensorService: sensor);
    final states = <CadenceState>[];
    final subscription = bloc.stream.listen(states.add);
    addTearDown(() async {
      await subscription.cancel();
      await bloc.close();
      await sensor.close();
    });

    bloc.add(StartCadenceDetection());
    await sensor.startInvoked.future;
    bloc.add(StopCadenceDetection());
    await Future<void>.delayed(Duration.zero);

    expect(sensor.stopListeningCalled, isFalse);

    final stopped = bloc.stream.firstWhere(
      (state) => state is CadenceLoaded && state.currentState == 'stopped',
    );
    startCompleter.complete();
    await stopped;
    await Future<void>.delayed(Duration.zero);

    expect(sensor.stopListeningCalled, isTrue);
    expect(states, [
      isA<CadenceLoading>(),
      isA<CadenceLoaded>().having(
        (state) => state.currentState,
        'currentState',
        'stopped',
      ),
    ]);
  });

  test('queued sensor data cannot overwrite the stopped phase', () async {
    final sensor = _FakeSensorService();
    final bloc = CadenceBloc(sensorService: sensor);
    final states = <CadenceState>[];
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    final subscription = bloc.stream.listen(states.add);
    addTearDown(subscription.cancel);

    final restarted = bloc.stream.firstWhere(
      (state) => state is CadenceLoading,
    );
    bloc.add(StopCadenceDetection());
    _emitSamples(sensor, (_) => 9.81);
    bloc.add(StartCadenceDetection());
    await restarted;

    expect(
      states.whereType<CadenceLoaded>().map((state) => state.currentState),
      ['stopped'],
    );
  });

  test('restores a notification stop queued before bloc registration',
      () async {
    final pendingStop = Completer<bool>();
    final sensor = _FakeSensorService();
    final trackingService = _FakeTrackingServiceController(
      pendingStop: pendingStop.future,
    );
    final bloc = CadenceBloc(
      sensorService: sensor,
      trackingService: trackingService,
    );
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    final stopped = bloc.stream.firstWhere(
      (state) => state is CadenceLoaded && state.currentState == 'stopped',
    );
    pendingStop.complete(true);
    await stopped;

    expect(trackingService.stopCalls, 1);
    expect(trackingService.clearPendingStopCalls, 1);
    expect(sensor.stopListeningCalls, 1);
  });

  test('failed foreground stop remains retryable', () async {
    final sensor = _FakeSensorService();
    final trackingService = _FakeTrackingServiceController(
      stopResults: [false, true],
    );
    final bloc = CadenceBloc(
      sensorService: sensor,
      trackingService: trackingService,
    );
    addTearDown(() async {
      await bloc.close();
      await sensor.close();
    });

    await _start(bloc);
    final stopped = bloc.stream.firstWhere(
      (state) => state is CadenceLoaded && state.currentState == 'stopped',
    );
    bloc.add(StopCadenceDetection());
    await trackingService.firstStopInvoked.future;
    await Future<void>.delayed(Duration.zero);

    expect(bloc.state, isA<CadenceLoading>());
    expect(sensor.stopListeningCalls, 0);

    bloc.add(StopCadenceDetection());
    await stopped;

    expect(trackingService.stopCalls, 2);
    expect(trackingService.clearPendingStopCalls, 1);
    expect(sensor.stopListeningCalls, 1);
  });
}

Future<void> _start(CadenceBloc bloc) async {
  final loading = bloc.stream.firstWhere((state) => state is CadenceLoading);
  bloc.add(StartCadenceDetection());
  await loading;
}

Future<CadenceLoaded> _nextLoaded(CadenceBloc bloc) => bloc.stream
    .firstWhere((state) => state is CadenceLoaded)
    .then((state) => state as CadenceLoaded)
    .timeout(const Duration(seconds: 2));

DateTime _emitSamples(
  _FakeSensorService sensor,
  double Function(int index) xAt, {
  Duration interval = const Duration(milliseconds: 20),
  int count = windowSize,
}) {
  final start = DateTime.utc(2026);
  for (var index = 0; index < count; index++) {
    sensor.add(
      AccelerometerEvent(
        xAt(index),
        0,
        0,
        start.add(Duration(microseconds: interval.inMicroseconds * index)),
      ),
    );
  }
  return start.add(
    Duration(microseconds: interval.inMicroseconds * (count - 1)),
  );
}

class _FakeSensorService implements SensorService {
  _FakeSensorService({this.startCompleter});

  final Completer<void>? startCompleter;
  final startInvoked = Completer<void>();
  var startListeningCalls = 0;
  var stopListeningCalls = 0;

  bool get startListeningCalled => startListeningCalls > 0;
  bool get stopListeningCalled => stopListeningCalls > 0;

  final _controller = StreamController<AccelerometerEvent>.broadcast(
    sync: true,
  );

  @override
  Stream<AccelerometerEvent> get accelerometerStream => _controller.stream;

  void add(AccelerometerEvent event) => _controller.add(event);

  Future<void> close() => _controller.close();

  @override
  Future<void> startListening() async {
    startListeningCalls++;
    if (!startInvoked.isCompleted) startInvoked.complete();
    if (startCompleter != null) await startCompleter!.future;
  }

  @override
  void stopListening() {
    stopListeningCalls++;
  }
}

class _FakeTrackingServiceController extends TrackingServiceController {
  _FakeTrackingServiceController({
    Future<bool>? pendingStop,
    this.stopResults = const [true],
  }) : pendingStop = pendingStop ?? Future<bool>.value(false);

  final Future<bool> pendingStop;
  final List<bool> stopResults;
  final firstStopInvoked = Completer<void>();
  var stopCalls = 0;
  var clearPendingStopCalls = 0;

  @override
  void addStopTrackingCallback(void Function(Object data) callback) {}

  @override
  void removeStopTrackingCallback(void Function(Object data) callback) {}

  @override
  Future<bool> hasPendingStop() => pendingStop;

  @override
  Future<void> clearPendingStop() async {
    clearPendingStopCalls++;
  }

  @override
  Future<void> startTracking() async {}

  @override
  Future<bool> stopTracking() async {
    stopCalls++;
    if (!firstStopInvoked.isCompleted) firstStopInvoked.complete();
    final resultIndex = stopCalls - 1;
    return resultIndex < stopResults.length ? stopResults[resultIndex] : true;
  }
}
