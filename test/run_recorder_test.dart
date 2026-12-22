import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pacify/features/cadence_detector/data/services/foreground_service.dart';
import 'package:pacify/features/cadence_detector/data/services/run_recorder.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:pacify/features/cadence_detector/presentation/bloc/cadence_bloc.dart';
import 'package:pacify/features/cadence_detector/presentation/pages/run_recorder_page.dart';
import 'package:sensors_plus/sensors_plus.dart';

void main() {
  final start = DateTime.utc(2026);
  late Directory directory;
  late _FakeSensorService sensor;
  late StreamController<GyroscopeEvent> gyroscope;
  late RunRecorder recorder;

  setUp(() {
    directory = Directory.systemTemp.createTempSync();
    sensor = _FakeSensorService();
    gyroscope = StreamController<GyroscopeEvent>.broadcast(sync: true);
    recorder = RunRecorder(
      sensor,
      gyroscope: () => gyroscope.stream,
      directory: () async => directory,
    );
  });

  tearDown(() async {
    await gyroscope.close();
    await sensor.controller.close();
    directory.deleteSync(recursive: true);
  });

  AccelerometerEvent sample(int index) => AccelerometerEvent(
        index.toDouble(),
        0.5,
        9.81,
        start.add(Duration(milliseconds: 20 * index)),
      );

  test('saves every sample while the detector pauses, until tracking stops',
      () async {
    final bloc = CadenceBloc(
      sensorService: recorder,
      trackingService: _FakeTrackingService(),
    );
    addTearDown(bloc.close);
    final loading = bloc.stream.firstWhere((state) => state is CadenceLoading);
    bloc.add(StartCadenceDetection());
    await loading;

    sensor.controller.add(sample(0));
    await recorder.startRecording('Front pocket');
    const count = windowSize * 2;
    for (var index = 0; index < count; index++) {
      sensor.controller.add(sample(index));
      gyroscope.add(GyroscopeEvent(1, 2, 3, sample(index).timestamp));
    }
    expect(recorder.elapsed.value?.inSeconds, 9);

    final stopped = bloc.stream.firstWhere(
      (state) => state is CadenceLoaded && state.currentState == 'stopped',
    );
    bloc.add(StopCadenceDetection());
    await stopped;

    expect(recorder.isRecording, isFalse);
    final file = (await recorder.recordings()).single;
    expect(file.path, endsWith('_front-pocket.csv'));
    final lines = file.readAsLinesSync();
    expect(lines.first, '# placement=Front pocket');
    final rows = lines.where((line) => line.startsWith('a,')).toList();
    expect(rows, hasLength(count));
    expect(
      rows[1],
      'a,${sample(1).timestamp.microsecondsSinceEpoch},1.0000,0.5000,9.8100',
    );
    expect(lines.where((line) => line.startsWith('g,')), hasLength(count));
  });

  test('keeps what was saved when the app is killed mid-run', () async {
    final subscription = recorder.accelerometerStream.listen((_) {});
    addTearDown(subscription.cancel);
    await recorder.startRecording('Hand');
    for (var index = 0; index < 250; index++) {
      sensor.controller.add(sample(index));
    }

    final file =
        Directory('${directory.path}/recordings').listSync().single as File;
    expect(
      file.readAsLinesSync().where((line) => line.startsWith('a,')),
      hasLength(200),
    );
  });

  test('stops and reports it when the recording can no longer be saved',
      () async {
    final subscription = recorder.accelerometerStream.listen((_) {});
    addTearDown(subscription.cancel);
    await recorder.startRecording('Hand');
    Directory('${directory.path}/recordings').deleteSync(recursive: true);
    for (var index = 0; index < 100; index++) {
      sensor.controller.add(sample(index));
    }

    expect(recorder.isRecording, isFalse);
    expect(recorder.writeFailed, isTrue);
  });

  testWidgets('records a run and lists it', (tester) async {
    var trackingStarts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RunRecorderPage(
          recorder: recorder,
          startTracking: () => trackingStarts++,
        ),
      ),
    );
    Future<void> settle() async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
    }

    await tester.tap(find.text('Start recording'));
    await settle();
    expect(recorder.isRecording, isFalse);

    await tester.tap(find.text('Front pocket'));
    await tester.pump();
    await tester.tap(find.text('Start recording'));
    await settle();
    expect(find.text('0:00'), findsOneWidget);
    expect(trackingStarts, 1);

    await tester.tap(find.text('Stop recording'));
    await settle();
    expect(find.text('Saved recordings'), findsOneWidget);
    expect(find.text('front pocket'), findsOneWidget);
  });
}

class _FakeSensorService implements SensorService {
  final controller = StreamController<AccelerometerEvent>.broadcast(sync: true);

  @override
  Stream<AccelerometerEvent> get accelerometerStream => controller.stream;

  @override
  Future<void> startListening() async {}

  @override
  void stopListening() {}
}

class _FakeTrackingService extends TrackingServiceController {
  @override
  void addStopTrackingCallback(void Function(Object data) callback) {}

  @override
  void removeStopTrackingCallback(void Function(Object data) callback) {}

  @override
  Future<bool> hasPendingStop() async => false;

  @override
  Future<void> clearPendingStop() async {}

  @override
  Future<void> startTracking() async {}

  @override
  Future<bool> stopTracking() async => true;
}
