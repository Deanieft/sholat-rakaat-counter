import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:permission_handler/permission_handler.dart';
import 'pose_rakaat_detector.dart';

List<CameraDescription> _cameras = [];

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SholatCounterApp());
}

class SholatCounterApp extends StatelessWidget {
  const SholatCounterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Penghitung Rakaat Sholat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const PrayerSelectionScreen(),
    );
  }
}

class PrayerOption {
  final String name;
  final int rakaat;
  const PrayerOption(this.name, this.rakaat);
}

const List<PrayerOption> prayerOptions = [
  PrayerOption('Subuh', 2),
  PrayerOption('Dzuhur', 4),
  PrayerOption('Ashar', 4),
  PrayerOption('Maghrib', 3),
  PrayerOption('Isya', 4),
];

class PrayerSelectionScreen extends StatefulWidget {
  const PrayerSelectionScreen({super.key});

  @override
  State<PrayerSelectionScreen> createState() => _PrayerSelectionScreenState();
}

class _PrayerSelectionScreenState extends State<PrayerSelectionScreen> {
  PrayerOption _selectedPrayer = prayerOptions[1]; // Default Dzuhur
  bool _isVoiceEnabled = true;

  Future<void> _startPrayer() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Izin kamera diperlukan untuk mulai.')),
      );
      return;
    }

    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PrayerCameraScreen(
          prayer: _selectedPrayer,
          initialVoiceEnabled: _isVoiceEnabled,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Penghitung Rakaat Sholat'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Pilih Sholat',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...prayerOptions.map((prayer) {
              final isSelected = prayer.name == _selectedPrayer.name;
              return Card(
                color: isSelected ? Colors.teal.shade50 : null,
                child: ListTile(
                  title: Text(
                    prayer.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text('${prayer.rakaat} Rakaat'),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle, color: Colors.teal)
                      : null,
                  onTap: () => setState(() => _selectedPrayer = prayer),
                ),
              );
            }),
            const SizedBox(height: 16),
            SwitchListTile(
              title: const Text('Suara Angka Rakaat'),
              subtitle: Text(
                _isVoiceEnabled ? 'Aktif (mengucapkan rakaat)' : 'Nonaktif (senyap)',
              ),
              value: _isVoiceEnabled,
              onChanged: (val) => setState(() => _isVoiceEnabled = val),
              secondary: Icon(
                _isVoiceEnabled ? Icons.volume_up : Icons.volume_off,
                color: Colors.teal,
              ),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: _startPrayer,
              icon: const Icon(Icons.play_arrow, size: 28),
              label: const Text(
                'PLAY & MULAI SHOLAT',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PrayerCameraScreen extends StatefulWidget {
  final PrayerOption prayer;
  final bool initialVoiceEnabled;

  const PrayerCameraScreen({
    super.key,
    required this.prayer,
    required this.initialVoiceEnabled,
  });

  @override
  State<PrayerCameraScreen> createState() => _PrayerCameraScreenState();
}

class _PrayerCameraScreenState extends State<PrayerCameraScreen> {
  CameraController? _cameraController;
  final PoseDetector _poseDetector = PoseDetector(
    options: PoseDetectorOptions(mode: PoseDetectionMode.stream),
  );
  final FlutterTts _tts = FlutterTts();

  late RakaatDetector _rakaatDetector;
  late bool _isVoiceEnabled;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _rakaatDetector = RakaatDetector(targetRakaat: widget.prayer.rakaat);
    _isVoiceEnabled = widget.initialVoiceEnabled;
    _initTts();
    _initCamera();
  }

  Future<void> _initTts() async {
    await _tts.setLanguage('id-ID');
    await _tts.setSpeechRate(0.5);
    if (_isVoiceEnabled) {
      await _tts.speak('Rakaat 1');
    }
  }

  Future<void> _initCamera() async {
    _cameras = await availableCameras();
    if (_cameras.isEmpty) return;
    // Gunakan kamera depan agar mudah memantau layar, atau belakang jika tersedia
    final camera = _cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => _cameras.first,
    );

    _cameraController = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    await _cameraController!.initialize();
    if (!mounted) return;

    await _cameraController!.startImageStream(_processCameraImage);
    setState(() {});
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      final inputImage = _convertCameraImage(image);
      if (inputImage == null) return;

      final poses = await _poseDetector.processImage(inputImage);
      if (poses.isNotEmpty) {
        final rakaatChanged = _rakaatDetector.processPose(poses.first);
        if (mounted) {
          setState(() {});
        }
        if (rakaatChanged && _isVoiceEnabled) {
          await _tts.speak('Rakaat ${_rakaatDetector.currentRakaat}');
        }
      }
    } finally {
      _isProcessing = false;
    }
  }

  InputImage? _convertCameraImage(CameraImage image) {
    final camera = _cameraController?.description;
    if (camera == null) return null;

    final rotation =
        InputImageRotationValue.fromRawValue(camera.sensorOrientation) ??
            InputImageRotation.rotation0deg;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    final allBytes = WriteBuffer();
    for (final plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }

    return InputImage.fromBytes(
      bytes: allBytes.done().buffer.asUint8List(),
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  String _postureLabel(PrayerPosture posture) {
    switch (posture) {
      case PrayerPosture.standing:
        return 'Berdiri';
      case PrayerPosture.rukuk:
        return 'Rukuk';
      case PrayerPosture.sujud:
        return 'Sujud';
      case PrayerPosture.sitting:
        return 'Duduk';
      case PrayerPosture.unknown:
        return 'Posisikan Full Body';
    }
  }

  @override
  void dispose() {
    _cameraController?.dispose();
    _poseDetector.close();
    _tts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _cameraController;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (controller != null && controller.value.isInitialized)
            CameraPreview(controller)
          else
            const Center(child: CircularProgressIndicator()),

          // Header: Nama Sholat & Tombol Suara
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton.filled(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Sholat ${widget.prayer.name}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton.filled(
                        onPressed: () {
                          setState(() => _isVoiceEnabled = !_isVoiceEnabled);
                          if (!_isVoiceEnabled) _tts.stop();
                        },
                        icon: Icon(
                          _isVoiceEnabled ? Icons.volume_up : Icons.volume_off,
                        ),
                      ),
                    ],
                  ),

                  // Tampilan Angka Rakaat Besar di Layar
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 36,
                      vertical: 20,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.65),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.tealAccent, width: 2),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'RAKAAT',
                          style: TextStyle(
                            color: Colors.tealAccent,
                            fontSize: 16,
                            letterSpacing: 2,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${_rakaatDetector.currentRakaat} / ${widget.prayer.rakaat}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 64,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Gerakan: ${_postureLabel(_rakaatDetector.currentPosture)}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
