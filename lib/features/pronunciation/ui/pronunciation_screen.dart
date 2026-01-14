import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:ui' as ui;

import '../../../core/phonetics/phonetic_maps.dart';
import '../../../core/diff/error_analysis.dart';
import '../services/audio_recorder_service.dart';
import '../services/speech_service.dart';
import '../services/mfcc_service.dart';
import '../ml/cnn_mispronunciation_model.dart';

class PronunciationScreen extends StatefulWidget {
  const PronunciationScreen({super.key});

  @override
  State<PronunciationScreen> createState() => _PronunciationScreenState();
}

class _PronunciationScreenState extends State<PronunciationScreen>
    with TickerProviderStateMixin {
  final _recorder = AudioRecorderService();
  final _speech = SpeechService();
  final _player = AudioPlayer();

  CnnMispronunciationModel? _cnn;

  String _target = phoneticDict.keys.first;
  String? _spoken;
  String? _audioPath;
  double? _cnnScore;
  List<EditOp> _edits = [];
  String? _error;

  bool _isRecording = false;
  bool _busy = false;

  late AnimationController _pulseController;
  late AnimationController _scaleController;
  late AnimationController _fadeController;

  @override
  void initState() {
    super.initState();
    _initAnimations();
    _init();
  }

  void _initAnimations() {
    _pulseController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);

    _scaleController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
  }

  Future<void> _init() async {
    await _speech.init();
    _cnn = await CnnMispronunciationModel.load();
    if (mounted) {
      _fadeController.forward();
      setState(() {});
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _scaleController.dispose();
    _fadeController.dispose();
    _player.dispose();
    _recorder.dispose();
    _speech.dispose();
    _cnn?.close();
    super.dispose();
  }

  Future<void> _startRecording() async {
    _scaleController.forward();
    final path = await _recorder.start();
    if (path == null) return;

    setState(() {
      _isRecording = true;
      _audioPath = path;
      _spoken = null;
      _cnnScore = null;
      _edits = [];
      _error = null;
    });
  }

  Future<void> _stopAndAnalyze() async {
    _scaleController.reverse();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      print('🎙️ Stopping recording...');
      final path = await _recorder.stop();
      if (path == null) {
        throw Exception('Failed to stop recording');
      }
      print('✅ Recording stopped at: $path');

      setState(() => _audioPath = path);

      // 1) speech-to-text
      print('🔊 Starting speech-to-text...');
      final spoken = await _speech.listenOnce(localeId: 'ar_SA');
      print('📝 Recognized: ${spoken ?? "(nothing)"}');

      // 2) diff analysis
      print('📊 Analyzing errors...');
      final edits = (spoken != null && spoken != _target)
          ? analyzeErrorType(_target, spoken)
          : <EditOp>[];
      print('📊 Found ${edits.length} errors');

      // 3) CNN - Extract MFCC and predict
      double? score;
      try {
        print('🤖 Extracting MFCC features...');
        if (_cnn != null) {
          final mfcc = await MfccService.extractMfccFromWav(path);
          print(
            '✅ MFCC extracted: ${mfcc.length} frames × ${mfcc.isNotEmpty ? mfcc[0].length : 0} coefficients',
          );

          if (mfcc.isNotEmpty) {
            print('🧠 Running CNN prediction...');
            score = _cnn!.predictFromMfcc(mfcc);
            print('✅ CNN score: $score');
          } else {
            print('⚠️ MFCC is empty, skipping CNN');
          }
        } else {
          print('⚠️ CNN model not loaded');
        }
      } catch (e) {
        print('❌ Error in MFCC/CNN: $e');
        setState(() => _error = 'خطأ في تحليل الصوت: $e');
      }

      setState(() {
        _isRecording = false;
        _busy = false;
        _spoken = spoken;
        _edits = edits;
        _cnnScore = score;
      });
    } catch (e) {
      print('❌ Error in _stopAndAnalyze: $e');
      setState(() {
        _isRecording = false;
        _busy = false;
        _error = 'خطأ: $e';
      });
    }
  }

  Future<void> _playAudio() async {
    if (_audioPath == null) return;
    await _player.play(DeviceFileSource(_audioPath!));
  }

  @override
  Widget build(BuildContext context) {
    final modelReady = _cnn != null;
    final isSuccess = _spoken != null && _spoken == _target;
    final hasError = _spoken != null && _spoken != _target;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        title: const Text(
          '🎙️ محلل النطق الذكي',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        centerTitle: true,
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.blue.shade900,
              Colors.blue.shade600,
              Colors.purple.shade500,
            ],
          ),
        ),
        child: !modelReady
            ? const _LoadingScreen()
            : FadeTransition(
                opacity: _fadeController,
                child: ListView(
                  padding: const EdgeInsets.only(
                    top: 100,
                    left: 16,
                    right: 16,
                    bottom: 16,
                  ),
                  children: [
                    _PremiumCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '🎯 اختر الكلمة المستهدفة',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _CustomDropdown(
                            value: _target,
                            items: phoneticDict.keys.toList(),
                            onChanged: (v) => setState(() => _target = v),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    _AnimatedRecordingButton(
                      isRecording: _isRecording,
                      isBusy: _busy,
                      onTap: _busy
                          ? null
                          : (_isRecording ? _stopAndAnalyze : _startRecording),
                      pulseController: _pulseController,
                      scaleController: _scaleController,
                    ),
                    const SizedBox(height: 32),
                    if (_busy) const _ProcessingCard(),
                    if (_error != null) _ErrorNotification(error: _error!),
                    if (_spoken != null || _audioPath != null) ...[
                      const SizedBox(height: 24),
                      _ComparisonSection(
                        target: _target,
                        spoken: _spoken,
                        isSuccess: isSuccess,
                        hasError: hasError,
                      ),
                      const SizedBox(height: 20),
                      if (_audioPath != null)
                        _PlaybackButton(onTap: _playAudio),
                    ],
                    if (hasError) ...[
                      const SizedBox(height: 24),
                      _ErrorAnalysisSection(edits: _edits),
                    ],
                    const SizedBox(height: 24),
                    _CNNAnalysisSection(cnnScore: _cnnScore),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
      ),
    );
  }
}

// Loading Screen
class _LoadingScreen extends StatefulWidget {
  const _LoadingScreen();

  @override
  State<_LoadingScreen> createState() => _LoadingScreenState();
}

class _LoadingScreenState extends State<_LoadingScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  late Animation<double> _rotateAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    )..repeat();

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.2).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.5, curve: Curves.easeInOut),
      ),
    );

    _rotateAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            // Rotating gradient ring
            RotationTransition(
              turns: _rotateAnimation,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.transparent,
                    width: 0,
                  ),
                  gradient: SweepGradient(
                    colors: [
                      Colors.cyan.withValues(alpha: 0.0),
                      Colors.cyan.withValues(alpha: 0.7),
                      Colors.blue.withValues(alpha: 0.7),
                      Colors.purple.withValues(alpha: 0.7),
                      Colors.cyan.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
                  ),
                ),
                child: Container(
                  margin: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.transparent,
                  ),
                ),
              ),
            ),
            // Pulsing icon
            ScaleTransition(
              scale: _scaleAnimation,
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.cyan.withValues(alpha: 0.6),
                      Colors.blue.withValues(alpha: 0.6),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.cyan.withValues(alpha: 0.3),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: const Icon(Icons.mic, size: 45, color: Colors.white),
              ),
            ),
          ],
        ),
        const SizedBox(height: 32),
        const Text(
          '🧠 جاري تحميل النموذج الذكي...',
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'يرجى الانتظار',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 14,
          ),
        ),
      ],
    ),
  );
}

// Premium Card
class _PremiumCard extends StatelessWidget {
  final Widget child;
  final Color? borderColor;

  const _PremiumCard({required this.child, this.borderColor});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: borderColor != null
              ? Border.all(color: borderColor!, width: 2.5)
              : Border.all(
                  color: Colors.white.withValues(alpha: 0.15),
                  width: 1,
                ),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.15),
              Colors.white.withValues(alpha: 0.08),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 25,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: borderColor?.withValues(alpha: 0.2) ??
                  Colors.transparent,
              blurRadius: 20,
              spreadRadius: -5,
            ),
          ],
        ),
        child: child,
      ),
    ),
  );
}

// Custom Dropdown
class _CustomDropdown extends StatelessWidget {
  final String value;
  final List<String> items;
  final Function(String) onChanged;

  const _CustomDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.4),
        width: 2,
      ),
      gradient: LinearGradient(
        colors: [
          Colors.white.withValues(alpha: 0.1),
          Colors.white.withValues(alpha: 0.05),
        ],
      ),
    ),
    child: DropdownButton<String>(
      value: value,
      items: items
          .map(
            (w) => DropdownMenuItem(
              value: w,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  w,
                  style: const TextStyle(
                    color: Colors.black87,
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          )
          .toList(),
      onChanged: (v) => onChanged(v!),
      isExpanded: true,
      underline: const SizedBox(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      dropdownColor: Colors.white,
      borderRadius: BorderRadius.circular(12),
      icon: Icon(
        Icons.keyboard_arrow_down_rounded,
        color: Colors.white.withValues(alpha: 0.8),
        size: 28,
      ),
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
      selectedItemBuilder: (context) => items
          .map(
            (w) => Align(
              alignment: Alignment.centerRight,
              child: Text(
                w,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
          )
          .toList(),
    ),
  );
}

// Animated Recording Button
class _AnimatedRecordingButton extends StatelessWidget {
  final bool isRecording;
  final bool isBusy;
  final VoidCallback? onTap;
  final AnimationController pulseController;
  final AnimationController scaleController;

  const _AnimatedRecordingButton({
    required this.isRecording,
    required this.isBusy,
    required this.onTap,
    required this.pulseController,
    required this.scaleController,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      children: [
        ScaleTransition(
          scale: Tween<double>(begin: 1.0, end: 0.95).animate(
            CurvedAnimation(parent: scaleController, curve: Curves.easeInOut),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (isRecording) ..._buildPulseRings(),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: isBusy ? null : onTap,
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: isRecording
                            ? [Colors.red.shade400, Colors.red.shade700]
                            : [Colors.cyan.shade300, Colors.blue.shade600],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: (isRecording ? Colors.red : Colors.blue)
                              .withValues(alpha: 0.5),
                          blurRadius: 30,
                          spreadRadius: 8,
                        ),
                        BoxShadow(
                          color: (isRecording ? Colors.red : Colors.blue)
                              .withValues(alpha: 0.2),
                          blurRadius: 50,
                          spreadRadius: 15,
                        ),
                      ],
                    ),
                    child: Icon(
                      isRecording ? Icons.stop : Icons.mic,
                      size: 55,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          isRecording
              ? '⏹️ جاري التسجيل...'
              : (isBusy ? '⏳ جاري المعالجة...' : '🎤 اضغط للتسجيل'),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ],
    ),
  );

  List<Widget> _buildPulseRings() {
    final animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: pulseController, curve: Curves.easeInOut),
    );

    return [
      AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Container(
          width: 110 + (60 * animation.value),
          height: 110 + (60 * animation.value),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.red.withValues(alpha: (1 - animation.value) * 0.5),
              width: 2,
            ),
          ),
        ),
      ),
      AnimatedBuilder(
        animation: animation,
        builder: (context, child) => Container(
          width: 110 + (120 * animation.value),
          height: 110 + (120 * animation.value),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.red.withValues(alpha: (1 - animation.value) * 0.25),
              width: 1.5,
            ),
          ),
        ),
      ),
    ];
  }
}

// Processing Card
class _ProcessingCard extends StatefulWidget {
  const _ProcessingCard();

  @override
  State<_ProcessingCard> createState() => _ProcessingCardState();
}

class _ProcessingCardState extends State<_ProcessingCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PremiumCard(
    child: Column(
      children: [
        SizedBox(
          width: 50,
          height: 50,
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(Colors.cyan.shade300),
            strokeWidth: 3,
          ),
        ),
        const SizedBox(height: 16),
        const Text(
          '✨ جاري تحليل النطق...',
          style: TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'يرجى الانتظار قليلاً',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 13,
          ),
        ),
      ],
    ),
  );
}

// Error Notification
class _ErrorNotification extends StatelessWidget {
  final String error;

  const _ErrorNotification({required this.error});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.red.shade300, width: 2),
          gradient: LinearGradient(
            colors: [
              Colors.red.withValues(alpha: 0.2),
              Colors.red.withValues(alpha: 0.1),
            ],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.red.withValues(alpha: 0.3),
              blurRadius: 15,
              spreadRadius: 0,
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red.shade300, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                error,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// Comparison Section
class _ComparisonSection extends StatelessWidget {
  final String target;
  final String? spoken;
  final bool isSuccess;
  final bool hasError;

  const _ComparisonSection({
    required this.target,
    required this.spoken,
    required this.isSuccess,
    required this.hasError,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: _AnimatedComparisonCard(
          title: '🎯 المستهدف',
          word: target,
          phonetic: toPhonetic(target),
          isGood: isSuccess,
          isBad: false,
          delay: const Duration(milliseconds: 100),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: _AnimatedComparisonCard(
          title: '🎧 المسموع',
          word: spoken ?? '—',
          phonetic: toPhonetic(spoken),
          isGood: isSuccess,
          isBad: hasError,
          delay: const Duration(milliseconds: 200),
        ),
      ),
    ],
  );
}

// Animated Comparison Card
class _AnimatedComparisonCard extends StatefulWidget {
  final String title;
  final String word;
  final String? phonetic;
  final bool isGood;
  final bool isBad;
  final Duration delay;

  const _AnimatedComparisonCard({
    required this.title,
    required this.word,
    required this.phonetic,
    required this.isGood,
    required this.isBad,
    required this.delay,
  });

  @override
  State<_AnimatedComparisonCard> createState() =>
      _AnimatedComparisonCardState();
}

class _AnimatedComparisonCardState extends State<_AnimatedComparisonCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    Future.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Color borderColor = Colors.white.withValues(alpha: 0.3);
    if (widget.isGood) borderColor = Colors.green.shade300;
    if (widget.isBad) borderColor = Colors.red.shade300;

    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0, 0.5),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut)),
      child: FadeTransition(
        opacity: _controller,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 2.5),
            gradient: LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0.15),
                Colors.white.withValues(alpha: 0.05),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: borderColor.withValues(alpha: 0.3),
                blurRadius: 15,
                spreadRadius: 0,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.word,
                style: TextStyle(
                  color: borderColor,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1,
                ),
              ),
              if (widget.phonetic != null && widget.phonetic!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  widget.phonetic!,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              if (widget.isGood)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: _StatusBadge(
                    text: '✅ صحيح تماماً',
                    color: Colors.green,
                  ),
                ),
              if (widget.isBad)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: _StatusBadge(text: '❌ يحتاج تصحيح', color: Colors.red),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// Status Badge
class _StatusBadge extends StatelessWidget {
  final String text;
  final Color color;

  const _StatusBadge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.25),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: color, width: 1.5),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color,
        fontWeight: FontWeight.bold,
        fontSize: 11,
        letterSpacing: 0.3,
      ),
    ),
  );
}

// Playback Button
class _PlaybackButton extends StatefulWidget {
  final VoidCallback onTap;

  const _PlaybackButton({required this.onTap});

  @override
  State<_PlaybackButton> createState() => _PlaybackButtonState();
}

class _PlaybackButtonState extends State<_PlaybackButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _controller.forward(),
    onExit: (_) => _controller.reverse(),
    child: ScaleTransition(
      scale: Tween<double>(
        begin: 1.0,
        end: 1.05,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: [Colors.amber.shade300, Colors.orange.shade600],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.orange.withValues(alpha: 0.4),
              blurRadius: 20,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(16),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.play_arrow, color: Colors.white, size: 26),
                  SizedBox(width: 10),
                  Text(
                    '▶️ تشغيل التسجيل',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// Error Analysis Section
class _ErrorAnalysisSection extends StatelessWidget {
  final List<EditOp> edits;

  const _ErrorAnalysisSection({required this.edits});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _SectionTitle('📝 تحليل الأخطاء اللغوية'),
      const SizedBox(height: 12),
      ...edits.asMap().entries.map((entry) {
        int index = entry.key;
        EditOp edit = entry.value;
        return _AnimatedErrorCard(
          text: formatEditOp(edit),
          delay: Duration(milliseconds: 100 * index),
        );
      }).toList(),
    ],
  );
}

// Animated Error Card
class _AnimatedErrorCard extends StatefulWidget {
  final String text;
  final Duration delay;

  const _AnimatedErrorCard({required this.text, required this.delay});

  @override
  State<_AnimatedErrorCard> createState() => _AnimatedErrorCardState();
}

class _AnimatedErrorCardState extends State<_AnimatedErrorCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    Future.delayed(widget.delay, () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SlideTransition(
    position: Tween<Offset>(
      begin: const Offset(-0.5, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut)),
    child: FadeTransition(
      opacity: _controller,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: Colors.red.withValues(alpha: 0.12),
          border: Border.all(
            color: Colors.red.withValues(alpha: 0.4),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(color: Colors.red.withValues(alpha: 0.1), blurRadius: 10),
          ],
        ),
        child: Row(
          children: [
            Icon(
              Icons.warning_rounded,
              color: Colors.orange.shade300,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// CNN Analysis Section
class _CNNAnalysisSection extends StatelessWidget {
  final double? cnnScore;

  const _CNNAnalysisSection({required this.cnnScore});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const _SectionTitle('🧠 تحليل جودة مخارج الحروف'),
      const SizedBox(height: 14),
      if (cnnScore == null)
        _PremiumCard(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                '📊 سيتم عرض التحليل بعد التسجيل',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 13,
                ),
              ),
            ),
          ),
        )
      else
        Builder(
          builder: (_) {
            final score = cnnScore!;
            final percentage = (score * 100).toStringAsFixed(1);
            final isGood = score < 0.5;
            return _PremiumPredictionCard(
              score: score,
              percentage: percentage,
              isGood: isGood,
            );
          },
        ),
    ],
  );
}

// Premium Prediction Card
class _PremiumPredictionCard extends StatefulWidget {
  final double score;
  final String percentage;
  final bool isGood;

  const _PremiumPredictionCard({
    required this.score,
    required this.percentage,
    required this.isGood,
  });

  @override
  State<_PremiumPredictionCard> createState() => _PremiumPredictionCardState();
}

class _PremiumPredictionCardState extends State<_PremiumPredictionCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = widget.isGood
        ? Colors.green.shade300
        : Colors.orange.shade300;

    return _PremiumCard(
      borderColor: borderColor,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.isGood ? '✅ نطق سليم' : '⚠️ يحتاج تحسين',
                style: TextStyle(
                  color: borderColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  letterSpacing: 0.5,
                ),
              ),
              ScaleTransition(
                scale: Tween<double>(begin: 0.5, end: 1.0).animate(
                  CurvedAnimation(
                    parent: _controller,
                    curve: Curves.elasticOut,
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: borderColor.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor, width: 1.5),
                  ),
                  child: Text(
                    '${widget.percentage}%',
                    style: TextStyle(
                      color: borderColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: LinearProgressIndicator(
              value: widget.score,
              minHeight: 10,
              backgroundColor: Colors.white.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(borderColor),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.isGood
                ? '🎉 ممتاز! مخارج الحروف سليمة جداً'
                : '💪 استمر في الممارسة لتحسين الأداء',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// Section Title
class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.bold,
      color: Colors.white,
      letterSpacing: 0.5,
    ),
  );
}
