import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pacify/features/cadence_detector/data/utils/amdf_processor.dart';

void main() {
  const sampleRate = 50.0;
  final processor = AmdfProcessor(sampleRate);

  test('finds a periodic cadence with sub-sample interpolation', () {
    const targetBpm = 180.0;
    final samples = List<double>.generate(
      256,
      (index) => sin(2 * pi * targetBpm / 60 * index / sampleRate),
    );

    final result = processor.analyze(samples);

    expect(result.bpm, closeTo(targetBpm, 1));
    expect(result.confidence, greaterThan(0.8));
  });

  test('keeps interpolation accurate near the search boundaries', () {
    for (final targetBpm in [91.0, 235.0, 239.0]) {
      final samples = List<double>.generate(
        256,
        (index) => sin(2 * pi * targetBpm / 60 * index / sampleRate),
      );

      final result = processor.analyze(samples);

      expect(result.bpm, closeTo(targetBpm, 2), reason: '$targetBpm BPM');
    }
  });

  test('prefers the first valley over a lower subharmonic', () {
    final samples = List<double>.generate(
      256,
      (index) => sin(2 * pi * 240 / 60 * index / sampleRate),
    );

    final result = processor.analyze(samples);

    expect(result.bestLag, inInclusiveRange(12, 13));
    expect(result.bpm, closeTo(240, 2));
    expect(result.confidence, greaterThan(AmdfProcessor.minimumConfidence));
  });

  List<double> footstrikes(
    double bpm, {
    double width = 0.06,
    double weakStep = 1,
    double impact = 12,
  }) =>
      List<double>.generate(256, (index) {
        final step = index / sampleRate * bpm / 60;
        final height = step.floor().isOdd ? impact * weakStep : impact;
        return 9.81 + height * exp(-pow((step % 1 - 0.5) / width, 2));
      });

  test('finds the cadence of short footstrikes across the range', () {
    for (var bpm = 90.0; bpm <= 240; bpm += 10) {
      final result = processor.analyze(footstrikes(bpm));

      expect(result.bpm, closeTo(bpm, 3), reason: '$bpm BPM');
      expect(
        result.confidence,
        greaterThanOrEqualTo(AmdfProcessor.minimumConfidence),
        reason: '$bpm BPM',
      );
    }
  });

  test('trusts sharp footstrikes that fall between two samples', () {
    for (final bpm in [195.0, 240.0]) {
      final result = processor.analyze(footstrikes(bpm, width: 0.03));

      expect(result.bpm, closeTo(bpm, 3), reason: '$bpm BPM');
      expect(
        result.confidence,
        greaterThanOrEqualTo(AmdfProcessor.minimumConfidence),
        reason: '$bpm BPM',
      );
    }
  });

  test('ignores the shallow valley of a second harmonic', () {
    final samples = List<double>.generate(256, (index) {
      final phase = 2 * pi * 125 / 60 * index / sampleRate;
      return sin(phase) + 0.35 * sin(2 * phase - 0.5);
    });

    final result = processor.analyze(samples);

    expect(result.bpm, closeTo(125, 3));
    expect(
      result.confidence,
      greaterThanOrEqualTo(AmdfProcessor.minimumConfidence),
    );
  });

  test('never reports uneven running at half the cadence', () {
    for (final width in [0.06, 0.12, 0.18]) {
      for (var bpm = 180.0; bpm <= 240; bpm += 2.5) {
        final result = processor.analyze(
          footstrikes(bpm, width: width, weakStep: 0.3, impact: 40),
        );

        expect(
          result.confidence < AmdfProcessor.minimumConfidence ||
              (result.bpm - bpm).abs() < 5,
          isTrue,
          reason: '$bpm BPM, width $width: ${result.bpm}',
        );
      }
    }
  });

  test('finds the cadence when left and right steps differ', () {
    for (final strideHarmonic in [0.5, 1.5]) {
      for (var bpm = 100.0; bpm <= 220; bpm += 10) {
        final samples = List<double>.generate(256, (index) {
          final step = 2 * pi * bpm / 60 * index / sampleRate;
          return 9.81 + 5 * sin(step) + 2.5 * sin(strideHarmonic * step);
        });

        final result = processor.analyze(samples);

        expect(result.bpm, closeTo(bpm, 3), reason: '$bpm BPM');
        expect(
          result.confidence,
          greaterThanOrEqualTo(AmdfProcessor.minimumConfidence),
          reason: '$bpm BPM',
        );
      }
    }
  });

  test('never reports motion faster than the range at half its pace', () {
    for (final bpm in [264.0, 272.0]) {
      final result = processor.analyze(footstrikes(bpm));

      expect(
        result.confidence,
        lessThan(AmdfProcessor.minimumConfidence),
        reason: '$bpm BPM',
      );
    }
  });

  test('rejects motion slower than the cadence range', () {
    for (final bpm in [78.0, 88.0]) {
      final samples = List<double>.generate(
        256,
        (index) => sin(2 * pi * bpm / 60 * index / sampleRate),
      );

      final result = processor.analyze(samples);

      expect(
        result.confidence,
        lessThan(AmdfProcessor.minimumConfidence),
        reason: '$bpm BPM',
      );
    }
  });

  test('measures uneven steps without favoring one foot', () {
    for (final bpm in [104.0, 157.0]) {
      final samples = List<double>.generate(256, (index) {
        final step = index / sampleRate * bpm / 60;
        final late = step.floor().isOdd ? 0.06 : 0;
        return 9.81 + 8 * exp(-pow((step % 1 - 0.4 - late) / 0.15, 2));
      });

      expect(processor.analyze(samples).bpm, closeTo(bpm, 2));
    }
  });

  test('finds walking under hand tremor and sensor ripple', () {
    final random = Random(7);
    final samples = List<double>.generate(
      256,
      (index) =>
          9.81 +
          3 * sin(2 * pi * 105 / 60 * index / sampleRate) +
          (random.nextDouble() - 0.5) * 7,
    );

    final result = processor.analyze(samples);

    expect(result.bpm, closeTo(105, 3));
    expect(
      result.confidence,
      greaterThanOrEqualTo(AmdfProcessor.minimumConfidence),
    );
  });

  test('assigns zero confidence to a stationary signal', () {
    final result = processor.analyze(List<double>.filled(256, 9.81));
    final visualization = processor.visualizationData(result.values);

    expect(result.confidence, 0);
    expect(visualization.similarities, everyElement(0));
  });

  test('rejects aperiodic stationary sensor noise', () {
    final random = Random(42);
    final samples = List<double>.generate(
      256,
      (_) => 9.81 + (random.nextDouble() - 0.5) * 0.04,
    );

    final result = processor.analyze(samples);

    expect(result.confidence, lessThan(AmdfProcessor.minimumConfidence));
  });

  test('keeps visualization bins ordered and inside cadence range', () {
    final samples = List<double>.generate(
      256,
      (index) => sin(2 * pi * 160 / 60 * index / sampleRate),
    );
    final visualization = processor.visualizationData(
      processor.analyze(samples).values,
    );

    expect(
      visualization.bpmBins,
      orderedEquals(visualization.bpmBins.toList()..sort()),
    );
    expect(
      visualization.bpmBins,
      everyElement(
        inInclusiveRange(AmdfProcessor.minBpm, AmdfProcessor.maxBpm),
      ),
    );
  });
}
