import 'package:speech_to_text/speech_to_text.dart';

class SpeechService {
  final SpeechToText _stt = SpeechToText();

  Future<bool> init() async {
    print('🔊 Initializing SpeechToText...');
    try {
      final result = await _stt.initialize();
      if (result) {
        print('✅ SpeechToText initialized');
      } else {
        print('❌ SpeechToText initialization failed');
      }
      return result;
    } catch (e) {
      print('❌ Error initializing SpeechToText: $e');
      return false;
    }
  }

  Future<String?> listenOnce({String localeId = 'ar_SA', Duration duration = const Duration(seconds: 3)}) async {
    print('🎤 Starting listen (locale: $localeId, duration: ${duration.inSeconds}s)...');

    try {
      if (!_stt.isAvailable) {
        print('❌ Speech recognition not available');
        return null;
      }

      String? finalText;

      await _stt.listen(
        localeId: localeId,
        listenFor: duration,
        pauseFor: duration,
        onResult: (result) {
          print('📝 STT Result: ${result.recognizedWords} (final: ${result.finalResult})');
          if (result.finalResult) {
            finalText = result.recognizedWords.trim();
          }
        },
      );

      print('🔊 Listen started, waiting for result...');

      // wait until finished
      await Future.delayed(duration + const Duration(milliseconds: 500));

      if (_stt.isListening) {
        print('⏹️ Stopping listener...');
        await _stt.stop();
      }

      print('📝 Final recognized text: ${finalText ?? "(empty)"}');

      if (finalText == null || finalText!.isEmpty) return null;
      return finalText;
    } catch (e) {
      print('❌ Error in listenOnce: $e');
      if (_stt.isListening) {
        await _stt.stop();
      }
      return null;
    }
  }

  Future<void> dispose() async {
    try {
      await _stt.cancel();
    } catch (e) {
      print('Error disposing SpeechService: $e');
    }
  }
}
