import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

class AudioRecorderService {
  final AudioRecorder _recorder = AudioRecorder();

  Future<String?> start() async {
    final hasPerm = await _recorder.hasPermission();
    if (!hasPerm) return null;

    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/recording.wav';

    // record يدعم WAV حسب المنصة، لو حصل مشاكل استخدم m4a ثم حوله بـ ffmpeg
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );

    return path;
  }

  Future<String?> stop() async {
    return _recorder.stop();
  }

  Future<void> dispose() async {
    await _recorder.dispose();
  }

  Future<List<int>> readBytes(String filePath) async {
    final f = File(filePath);
    return f.readAsBytes();
  }
}
