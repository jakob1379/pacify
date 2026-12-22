import 'dart:math';

class AmdfResult {
  const AmdfResult({
    required this.bpm,
    required this.confidence,
    required this.bestLag,
    required this.values,
  });

  final double bpm;
  final double confidence;
  final int bestLag;
  final Map<int, double> values;
}

/// Estimates cadence with the Average Magnitude Difference Function (AMDF).
///
/// AMDF compares a signal with lagged copies of itself. Periodic motion creates
/// a valley at its period; parabolic interpolation around that valley provides
/// a fractional lag before conversion to beats per minute.
class AmdfProcessor {
  AmdfProcessor(this.sampleRate) : assert(sampleRate > 0);

  static const double minBpm = 90;
  static const double maxBpm = 240;
  static const double minimumConfidence = 0.1;
  static const double _smoothingSeconds = 0.14;
  static const double _slowestRunBpm = 120;
  static const double _runningImpact = 7;

  final double sampleRate;

  /// Finds the pace, or a result with zero confidence when there is none.
  ///
  /// Uneven running repeats every two steps and can look like walking at half
  /// the pace. Walking never hits this hard, so such a reading is dropped.
  AmdfResult analyze(List<double> samples) {
    final result = _findPace(samples);
    if (result.bpm == 0 ||
        result.bpm >= _slowestRunBpm ||
        _standardDeviation(samples) < _runningImpact) {
      return result;
    }
    return AmdfResult(
      bpm: 0,
      confidence: 0,
      bestLag: 0,
      values: result.values,
    );
  }

  AmdfResult _findPace(List<double> samples) {
    final smoothed = _smooth(samples);
    final values = computeAmdfValues(smoothed);
    final strides = AmdfProcessor(sampleRate * 2).computeAmdfValues(smoothed);
    final bestLag = findBestLag(values);
    if (bestLag == 0) return _analyzeStride(values, strides);

    final rawBpm = sampleRate * 60 / _refineLag(values, strides, bestLag);
    if (rawBpm < minBpm - 1) {
      return AmdfResult(bpm: 0, confidence: 0, bestLag: 0, values: values);
    }
    final bpm = rawBpm.clamp(minBpm, maxBpm);
    return AmdfResult(
      bpm: bpm,
      confidence: calculateConfidence(values, bestLag),
      bestLag: bestLag,
      values: values,
    );
  }

  /// Falls back to the two-step valley when uneven steps hide the one-step one.
  ///
  /// A phone on one side of the body moves differently on left and right steps,
  /// so only every second step repeats. The curve must still dip at one step, or
  /// slow walking would be reported at twice its pace. A one-step valley deep
  /// enough to trust was already rejected by [findBestLag].
  AmdfResult _analyzeStride(
    Map<int, double> values,
    Map<int, double> strides,
  ) {
    final dip = 0.95 * values.values.fold(0.0, (a, b) => a + b) / values.length;
    for (final lag in strides.keys) {
      final left = strides[lag - 1];
      final center = strides[lag]!;
      final right = strides[lag + 1];
      if (left == null || right == null || center > left || center > right) {
        continue;
      }
      final stepLag = lag ~/ 2;
      final confidence = calculateConfidence(strides, lag);
      final rawBpm = sampleRate * 120 / _interpolateLag(strides, lag);
      if (confidence >= minimumConfidence &&
          rawBpm >= minBpm - 1 &&
          values[stepLag]! < dip &&
          calculateConfidence(values, stepLag) < minimumConfidence) {
        return AmdfResult(
          bpm: rawBpm.clamp(minBpm, maxBpm),
          confidence: confidence,
          bestLag: stepLag,
          values: values,
        );
      }
    }
    return AmdfResult(bpm: 0, confidence: 0, bestLag: 0, values: values);
  }

  /// Computes mean absolute differences for the cadence lag range.
  ///
  /// One supporting lag is included on either side so estimates at 90 and
  /// 240 BPM can still use three-point interpolation.
  Map<int, double> computeAmdfValues(List<double> samples) {
    if (samples.length < 3) return const {};

    final minCandidateLag = (sampleRate * 60 / maxBpm).floor();
    final maxCandidateLag = (sampleRate * 60 / minBpm).ceil();
    final firstLag = (minCandidateLag - 1).clamp(1, samples.length - 1);
    final lastLag = (maxCandidateLag + 1).clamp(1, samples.length - 1);
    if (firstLag > lastLag) return const {};

    final values = <int, double>{};
    for (var lag = firstLag; lag <= lastLag; lag++) {
      var difference = 0.0;
      final comparisons = samples.length - lag;
      for (var index = 0; index < comparisons; index++) {
        difference += (samples[index + lag] - samples[index]).abs();
      }
      values[lag] = difference / comparisons;
    }
    return values;
  }

  /// Returns the first AMDF valley deep enough to trust, or 0 if there is none.
  ///
  /// Short impacts leave a rippled plateau before the true period, so a local
  /// minimum alone is not a period. Periodic signals also create valleys at
  /// integer multiples of their true period. A curve that is already below its
  /// mean at half the lag usually means the valley is such a multiple (240 BPM
  /// seen as 120), and is rejected.
  int findBestLag(Map<int, double> values) {
    final minLag = (sampleRate * 60 / maxBpm).floor();
    final maxLag = (sampleRate * 60 / minBpm).ceil();
    final candidateLags = values.keys
        .where((lag) => lag >= minLag && lag <= maxLag)
        .toList()
      ..sort();

    if (candidateLags.isEmpty) return 0;

    final mean = values.values.reduce((a, b) => a + b) / values.length;
    for (final lag in candidateLags) {
      final left = values[lag - 1];
      final center = values[lag]!;
      final right = values[lag + 1];
      if (left != null &&
          right != null &&
          center <= left &&
          center <= right &&
          calculateConfidence(values, lag) >= minimumConfidence) {
        return (values[lag ~/ 2] ?? mean) < mean ? 0 : lag;
      }
    }
    return 0;
  }

  /// Scores valley prominence from 0 (flat/noisy) to 1 (strongly periodic).
  ///
  /// A useful cadence valley is substantially lower than the rest of the AMDF
  /// curve. Ratios at or above 0.5 are treated as noise; deeper valleys are
  /// scaled linearly into the 0-1 range. AMDF valleys are V-shaped, so the depth
  /// is taken at the tip of the V, which can lie between two lags.
  double calculateConfidence(Map<int, double> values, int bestLag) {
    if (values.length < 4 || !values.containsKey(bestLag)) return 0;

    var surroundingTotal = 0.0;
    var surroundingCount = 0;
    for (final entry in values.entries) {
      if ((entry.key - bestLag).abs() <= 1) continue;
      surroundingTotal += entry.value;
      surroundingCount++;
    }
    if (surroundingCount == 0) return 0;

    final surroundingMean = surroundingTotal / surroundingCount;
    if (surroundingMean <= 1e-12) return 0;

    final center = values[bestLag]!;
    final left = values[bestLag - 1] ?? center;
    final right = values[bestLag + 1] ?? center;
    final valleyFloor = center - (left - right).abs() / 2;
    final valleyRatio = valleyFloor / surroundingMean;
    return (1 - 2 * valleyRatio).clamp(0, 1);
  }

  /// Returns ascending BPM bins and normalized inverted AMDF values for debug
  /// visualization. Flat signals produce zeroes rather than artificial peaks.
  ({List<double> bpmBins, List<double> similarities}) visualizationData(
    Map<int, double> values,
  ) {
    final entries = values.entries
        .map(
          (entry) => (bpm: sampleRate * 60 / entry.key, value: entry.value),
        )
        .where((entry) => entry.bpm >= minBpm && entry.bpm <= maxBpm)
        .toList()
      ..sort((a, b) => a.bpm.compareTo(b.bpm));
    if (entries.isEmpty) return (bpmBins: const [], similarities: const []);

    final maximum = entries
        .map((entry) => entry.value)
        .reduce((left, right) => left > right ? left : right);
    return (
      bpmBins: entries.map((entry) => entry.bpm).toList(),
      similarities: maximum <= 1e-12
          ? List<double>.filled(entries.length, 0)
          : entries
              .map(
                (entry) => (1 - entry.value / maximum).clamp(0, 1).toDouble(),
              )
              .toList(),
    );
  }

  double _standardDeviation(List<double> samples) {
    final mean = samples.reduce((a, b) => a + b) / samples.length;
    final squares = samples.fold(0.0, (sum, x) => sum + pow(x - mean, 2));
    return sqrt(squares / samples.length);
  }

  /// Moving average that removes impact ripple but keeps the step rhythm.
  List<double> _smooth(List<double> samples) {
    final width = (_smoothingSeconds * sampleRate).round();
    if (width < 2 || samples.length < width) return samples;

    var sum = 0.0;
    final smoothed = <double>[];
    for (var index = 0; index < samples.length; index++) {
      sum += samples[index];
      if (index >= width) sum -= samples[index - width];
      if (index >= width - 1) smoothed.add(sum / width);
    }
    return smoothed;
  }

  /// Measures the step over two steps when that valley is visible.
  ///
  /// Left and right steps differ, which shifts the one-step valley. The two-step
  /// valley is not shifted, and halving it halves the rounding error.
  double _refineLag(
    Map<int, double> values,
    Map<int, double> strides,
    int bestLag,
  ) {
    int? strideLag;
    for (var lag = 2 * bestLag - 2; lag <= 2 * bestLag + 2; lag++) {
      final left = strides[lag - 1];
      final center = strides[lag];
      final right = strides[lag + 1];
      if (left == null || center == null || right == null) continue;
      if (center > left || center > right) continue;
      if (strideLag == null || center < strides[strideLag]!) strideLag = lag;
    }
    return strideLag == null
        ? _interpolateLag(values, bestLag)
        : _interpolateLag(strides, strideLag) / 2;
  }

  double _interpolateLag(Map<int, double> values, int bestLag) {
    final left = values[bestLag - 1];
    final center = values[bestLag];
    final right = values[bestLag + 1];
    if (left == null || center == null || right == null) {
      return bestLag.toDouble();
    }

    final denominator = left - 2 * center + right;
    if (denominator.abs() <= 1e-12) return bestLag.toDouble();

    final offset = (0.5 * (left - right) / denominator).clamp(-0.5, 0.5);
    return bestLag + offset;
  }
}
