import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:pacify/features/cadence_detector/data/services/sensor_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

const _rowsPerWrite = 100;

/// Passes sensor data through to the detector and can save a raw copy to a file.
///
/// Rows are `sensor,microseconds,x,y,z`, where sensor is `a` (accelerometer,
/// m/s²) or `g` (gyroscope, rad/s). The gyroscope gives an independent pace to
/// check the detector against.
class RunRecorder implements SensorService {
  RunRecorder(
    this._sensors, {
    Stream<GyroscopeEvent> Function()? gyroscope,
    Future<Directory> Function()? directory,
  })  : _gyroscope = gyroscope ?? _deviceGyroscope,
        _directory = directory ?? getApplicationDocumentsDirectory;

  final SensorService _sensors;
  final Stream<GyroscopeEvent> Function() _gyroscope;
  final Future<Directory> Function() _directory;
  final StringBuffer _rows = StringBuffer();

  StreamSubscription<GyroscopeEvent>? _gyroscopeSubscription;
  File? _file;
  DateTime? _firstSample;
  int _rowCount = 0;

  /// Recorded time, or null when not recording.
  final ValueNotifier<Duration?> elapsed = ValueNotifier(null);
  bool writeFailed = false;
  bool trackingStopped = false;

  bool get isRecording => _file != null;

  @override
  Stream<AccelerometerEvent> get accelerometerStream =>
      _sensors.accelerometerStream.map((event) {
        _record('a', event.timestamp, event.x, event.y, event.z);
        return event;
      });

  @override
  Future<void> startListening() => _sensors.startListening();

  @override
  void stopListening() {
    if (isRecording) trackingStopped = true;
    stopRecording();
    _sensors.stopListening();
  }

  Future<void> startRecording(String placement) async {
    final directory = await _recordingsDirectory();
    if (isRecording) return;

    final startedAt = DateTime.now();
    var nameTime = startedAt;
    File file;
    // Names have whole seconds, so take the next free one to avoid a clash.
    while ((file = _fileFor(directory, nameTime, placement)).existsSync()) {
      nameTime = nameTime.add(const Duration(seconds: 1));
    }
    file.writeAsStringSync(
      '# placement=$placement\n'
      '# started=${startedAt.toUtc().toIso8601String()}\n'
      'sensor,microseconds,x,y,z\n',
    );
    _file = file;
    _firstSample = null;
    _rowCount = 0;
    writeFailed = false;
    trackingStopped = false;
    _gyroscopeSubscription = _gyroscope().listen(
      (event) => _record('g', event.timestamp, event.x, event.y, event.z),
      onError: (_) => _rows.writeln('# gyroscope failed'),
    );
    elapsed.value = Duration.zero;
  }

  void stopRecording() {
    if (!isRecording) return;
    _write();
    _close();
  }

  /// Saved recordings, newest first.
  Future<List<File>> recordings() async {
    final directory = await _recordingsDirectory();
    return directory
        .listSync()
        .whereType<File>()
        .where((file) => file.path != _file?.path)
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
  }

  Future<Directory> _recordingsDirectory() async {
    final root = await _directory();
    return Directory('${root.path}/recordings')..createSync(recursive: true);
  }

  File _fileFor(Directory directory, DateTime time, String placement) {
    final name = '${time.toIso8601String().split('.').first}_$placement'
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9_]+'), '-');
    return File('${directory.path}/$name.csv');
  }

  void _record(
      String sensor, DateTime timestamp, double x, double y, double z) {
    if (!isRecording) return;
    final firstSample = _firstSample ??= timestamp;
    _rows.writeln(
      '$sensor,${timestamp.microsecondsSinceEpoch},'
      '${x.toStringAsFixed(4)},${y.toStringAsFixed(4)},${z.toStringAsFixed(4)}',
    );
    if (++_rowCount % _rowsPerWrite != 0) return;
    _write();
    if (isRecording) elapsed.value = timestamp.difference(firstSample);
  }

  void _write() {
    try {
      _file?.writeAsStringSync('$_rows', mode: FileMode.append);
    } on FileSystemException {
      writeFailed = true;
      _close();
    }
    _rows.clear();
  }

  void _close() {
    _file = null;
    unawaited(_gyroscopeSubscription?.cancel());
    _gyroscopeSubscription = null;
    elapsed.value = null;
  }
}

Stream<GyroscopeEvent> _deviceGyroscope() => gyroscopeEventStream(
      samplingPeriod: const Duration(
        microseconds:
            Duration.microsecondsPerSecond ~/ SensorService.samplingRate,
      ),
    );
