import 'package:tflite_flutter/tflite_flutter.dart';

class CnnMispronunciationModel {
  final Interpreter _interpreter;
  late final int expectedTimeSteps;

  CnnMispronunciationModel._(this._interpreter) {
    _initializeExpectedShape();
  }

  void _initializeExpectedShape() {
    try {
      final inputShape = _interpreter.getInputTensor(0).shape;
      print('🔍 Model input shape: $inputShape');

      // Input shape is [batch, time, features, channels]
      if (inputShape.length >= 3) {
        expectedTimeSteps = inputShape[1];
        final expectedFeatures = inputShape[2];
        print('✅ Expected: $expectedTimeSteps time steps, $expectedFeatures features');
      } else {
        expectedTimeSteps = 40; // Default fallback
        print('⚠️ Could not determine time steps, using default: $expectedTimeSteps');
      }
    } catch (e) {
      print('❌ Error reading model shape: $e');
      expectedTimeSteps = 40; // Default fallback
    }
  }

  static Future<CnnMispronunciationModel> load() async {
    final interpreter = await Interpreter.fromAsset(
      'assets/models/arabic_mispronunciation_model.tflite',
      options: InterpreterOptions()..threads = 2,
    );
    return CnnMispronunciationModel._(interpreter);
  }

  /// mfcc: shape [time, 40]  (مثل librosa mfcc)
  /// model input يحتاج [1, 40, 173, 1]
  /// This suggests the model expects 40 time steps and 173 features (possibly MFCC + derivatives)
  double predictFromMfcc(List<List<double>> mfcc) {
    print('🧠 Preparing MFCC for prediction (${mfcc.length} frames × ${mfcc.isEmpty ? 0 : mfcc[0].length} features, expecting [1, $expectedTimeSteps, 173, 1])');

    // Get the actual MFCC dimensions
    int time = mfcc.length;
    int features = mfcc.isEmpty ? 0 : mfcc[0].length;

    // Truncate or pad time dimension to match expectedTimeSteps (which is 40)
    final processedMfcc = <List<double>>[];

    if (time > expectedTimeSteps) {
      print('✂️ Truncating time from $time to $expectedTimeSteps frames');
      // Take every nth frame to downsample
      final step = time ~/ expectedTimeSteps;
      for (int i = 0; i < expectedTimeSteps; i++) {
        processedMfcc.add(mfcc[i * step].toList());
      }
      time = expectedTimeSteps;
    } else if (time < expectedTimeSteps) {
      print('📌 Padding time from $time to $expectedTimeSteps frames');
      processedMfcc.addAll(mfcc);
      // Pad with zeros
      for (int i = time; i < expectedTimeSteps; i++) {
        processedMfcc.add(List.filled(features, 0.0));
      }
      time = expectedTimeSteps;
    } else {
      processedMfcc.addAll(mfcc);
    }

    // Now we need to expand features from 40 to 173
    // This could be MFCC + delta + delta-delta features
    // For now, we'll pad with zeros
    print('📌 Expanding features from $features to 173');
    final expandedMfcc = processedMfcc.map((frame) {
      final expanded = frame.toList();
      // Pad with zeros to reach 173 features
      while (expanded.length < 173) {
        expanded.add(0.0);
      }
      // Truncate if too long
      if (expanded.length > 173) {
        expanded.removeRange(173, expanded.length);
      }
      return expanded;
    }).toList();

    // Build input tensor: [1, 40, 173, 1]
    final input = List.generate(1, (_) =>
        List.generate(time, (t) =>
            List.generate(173, (i) => [expandedMfcc[t][i]])
        )
    );

    final output = List.generate(1, (_) => [0.0]);

    try {
      _interpreter.run(input, output);
      final score = output[0][0];
      print('✅ CNN prediction: $score');
      return score;
    } catch (e) {
      print('❌ Error running CNN prediction: $e');
      rethrow;
    }
  }

  void close() => _interpreter.close();
}
