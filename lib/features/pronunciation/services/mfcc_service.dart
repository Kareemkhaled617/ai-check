import 'dart:io';
import 'dart:math' as math;

/// MFCC (Mel-Frequency Cepstral Coefficients) extraction service
/// for audio feature extraction before CNN inference
class MfccService {
  static const int sampleRate = 16000;
  static const int numMfccCoeffs = 40;
  static const int fftSize = 512;
  static const int hopLength = 160; // 10ms hop at 16kHz
  static const int numMelBands = 128;

  /// Extract MFCC features from a WAV file
  /// Returns a 2D list: [time_steps, numMfccCoeffs]
  static Future<List<List<double>>> extractMfccFromWav(String filePath) async {
    final file = File(filePath);
    final bytes = await file.readAsBytes();
    return extractMfccFromBytes(bytes);
  }

  /// Extract MFCC from raw audio bytes
  static List<List<double>> extractMfccFromBytes(List<int> wavBytes) {
    print('🎵 Starting MFCC extraction...');

    // Parse WAV header and extract PCM data
    final pcm = _parsePcmFromWav(wavBytes);
    if (pcm.isEmpty) {
      print('❌ Failed to parse PCM data');
      return [];
    }

    // Apply pre-emphasis
    print('📌 Applying pre-emphasis filter...');
    final emphasized = _applyPreEmphasis(pcm);

    // Frame the signal
    print('📌 Framing signal...');
    final frames = _frameSignal(emphasized);
    if (frames.isEmpty) {
      print('❌ No frames created');
      return [];
    }
    print('✅ Created ${frames.length} frames');

    // Apply Hamming window and compute power spectrum
    print('📌 Computing spectrogram...');
    final spectrogram = _computeSpectrogram(frames);

    // Apply Mel filterbank
    print('📌 Applying Mel filterbank...');
    final melSpec = _applyMelFilterbank(spectrogram);

    // Log scale
    print('📌 Applying log scale...');
    final logMelSpec = melSpec.map((frame) {
      return frame.map((x) => math.log(x + 1e-9)).toList();
    }).toList();

    // DCT to get MFCCs
    print('📌 Applying DCT...');
    final mfcc = _applyDct(logMelSpec);

    print('✅ MFCC extraction complete: ${mfcc.length} frames');
    return mfcc;
  }

  /// Parse PCM audio data from WAV file
  static List<double> _parsePcmFromWav(List<int> wavBytes) {
    try {
      print('📊 Parsing WAV file (${wavBytes.length} bytes)...');

      if (wavBytes.length < 44) {
        throw Exception('WAV file too small (< 44 bytes header)');
      }

      // WAV header structure:
      // 0-3: "RIFF"
      // 4-7: File size - 8
      // 8-11: "WAVE"
      // 12-15: "fmt "
      // 16-19: Subchunk1 size (usually 16 for PCM)
      // 20-21: Audio format (1 for PCM)
      // 22-23: Number of channels
      // 24-27: Sample rate
      // 28-31: Byte rate
      // 32-33: Block align
      // 34-35: Bits per sample

      // Verify RIFF header
      if (wavBytes[0] != 82 || wavBytes[1] != 73 || wavBytes[2] != 70 || wavBytes[3] != 70) {
        throw Exception('Invalid RIFF header');
      }

      // Find "data" chunk
      int dataOffset = 0;
      for (int i = 0; i < wavBytes.length - 4; i++) {
        if (wavBytes[i] == 100 && // 'd'
            wavBytes[i + 1] == 97 && // 'a'
            wavBytes[i + 2] == 116 && // 't'
            wavBytes[i + 3] == 97) { // 'a'
          dataOffset = i + 8;
          print('✅ Found data chunk at offset $dataOffset');
          break;
        }
      }

      if (dataOffset == 0) {
        throw Exception('No data chunk found in WAV file');
      }

      // Extract PCM samples (assuming 16-bit little-endian)
      final pcm = <double>[];
      for (int i = dataOffset; i < wavBytes.length - 1; i += 2) {
        int sample = wavBytes[i] | (wavBytes[i + 1] << 8);
        // Convert from signed 16-bit to double (-1.0 to 1.0)
        if (sample > 32767) sample -= 65536;
        pcm.add(sample / 32768.0);
      }

      print('✅ Extracted ${pcm.length} PCM samples');
      return pcm;
    } catch (e) {
      print('❌ Error parsing WAV: $e');
      return [];
    }
  }

  /// Apply pre-emphasis filter to reduce noise
  static List<double> _applyPreEmphasis(List<double> pcm, {double coeff = 0.97}) {
    final emphasized = <double>[pcm[0]];
    for (int i = 1; i < pcm.length; i++) {
      emphasized.add(pcm[i] - coeff * pcm[i - 1]);
    }
    return emphasized;
  }

  /// Frame the signal into overlapping windows
  static List<List<double>> _frameSignal(List<double> signal) {
    final frames = <List<double>>[];

    for (int start = 0; start + fftSize <= signal.length; start += hopLength) {
      frames.add(signal.sublist(start, start + fftSize).toList());
    }

    return frames;
  }

  /// Compute power spectrogram using FFT
  static List<List<double>> _computeSpectrogram(List<List<double>> frames) {
    final spectrogram = <List<double>>[];

    for (final frame in frames) {
      // Apply Hamming window
      final windowed = _applyHammingWindow(frame);

      // Compute FFT (using simple power spectrum for now)
      final fft = _simpleFft(windowed);

      // Take power (magnitude squared)
      final power = fft.map((x) => x * x).toList();

      spectrogram.add(power);
    }

    return spectrogram;
  }

  /// Apply Hamming window
  static List<double> _applyHammingWindow(List<double> frame) {
    final windowed = <double>[];
    for (int i = 0; i < frame.length; i++) {
      final w = 0.54 - 0.46 * math.cos(2 * math.pi * i / (frame.length - 1));
      windowed.add(frame[i] * w);
    }
    return windowed;
  }

  /// Simple FFT approximation (for demonstration)
  /// A real implementation would use a proper FFT library
  static List<double> _simpleFft(List<double> frame) {
    // For now, use DFT which is simpler but slower
    final n = frame.length;
    final real = List<double>.filled(n, 0);
    final imag = List<double>.filled(n, 0);

    for (int k = 0; k < n; k++) {
      double sumReal = 0;
      double sumImag = 0;

      for (int n_ = 0; n_ < n; n_++) {
        final angle = -2 * math.pi * k * n_ / n;
        sumReal += frame[n_] * math.cos(angle);
        sumImag += frame[n_] * math.sin(angle);
      }

      real[k] = sumReal;
      imag[k] = sumImag;
    }

    // Return magnitude
    return List.generate(n, (i) => math.sqrt(real[i] * real[i] + imag[i] * imag[i]));
  }

  /// Apply Mel-scale filterbank
  static List<List<double>> _applyMelFilterbank(List<List<double>> spectrogram) {
    final melSpec = <List<double>>[];

    for (final frame in spectrogram) {
      final melFrame = <double>[];

      for (int m = 0; m < numMelBands; m++) {
        double energy = 0;

        // Simple triangular filters
        final lower = (m * frame.length) ~/ numMelBands;
        final center = ((m + 1) * frame.length) ~/ numMelBands;
        final upper = ((m + 2) * frame.length) ~/ numMelBands;

        for (int k = lower; k < center && k < frame.length; k++) {
          energy += frame[k] * (k - lower) / (center - lower + 1);
        }

        for (int k = center; k < upper && k < frame.length; k++) {
          energy += frame[k] * (upper - k) / (upper - center + 1);
        }

        melFrame.add(math.max(energy, 1e-9));
      }

      melSpec.add(melFrame);
    }

    return melSpec;
  }

  /// Apply Discrete Cosine Transform to get MFCCs
  static List<List<double>> _applyDct(List<List<double>> logMelSpec) {
    final mfcc = <List<double>>[];

    for (final melFrame in logMelSpec) {
      final mfccFrame = <double>[];

      for (int i = 0; i < numMfccCoeffs && i < melFrame.length; i++) {
        double sum = 0;

        for (int j = 0; j < melFrame.length; j++) {
          sum += melFrame[j] * math.cos(math.pi * i * (j + 0.5) / melFrame.length);
        }

        mfccFrame.add(sum);
      }

      // Pad if necessary
      while (mfccFrame.length < numMfccCoeffs) {
        mfccFrame.add(0.0);
      }

      mfcc.add(mfccFrame);
    }

    return mfcc;
  }
}

