import 'dart:math' as math;
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

enum PrayerPosture {
  unknown,
  standing, // Berdiri (Qiyam / I'tidal)
  rukuk,    // Rukuk (membungkuk ~90 derajat)
  sujud,    // Sujud (kepala & bahu dekat lantai)
  sitting,  // Duduk di antara dua sujud / Tasyahud
}

class RakaatDetector {
  int currentRakaat = 1;
  final int targetRakaat;
  PrayerPosture currentPosture = PrayerPosture.unknown;

  // State machine flags untuk 1 rakaat:
  // Berdiri -> Rukuk -> Sujud 1 -> Duduk -> Sujud 2 -> Berdiri (Rakaat + 1)
  bool _hasRukuk = false;
  int _sujudCount = 0;
  bool _wasInSujud = false;

  // Debounce agar tidak gampang salah deteksi karena noise kamera
  PrayerPosture _pendingPosture = PrayerPosture.unknown;
  int _stableFrames = 0;
  static const int _requiredStableFrames = 6;

  RakaatDetector({required this.targetRakaat});

  /// Mengembalikan true jika rakaat bertambah
  bool processPose(Pose pose) {
    final detected = _classifyPosture(pose);
    if (detected == PrayerPosture.unknown) return false;

    if (detected == _pendingPosture) {
      _stableFrames++;
    } else {
      _pendingPosture = detected;
      _stableFrames = 1;
    }

    if (_stableFrames < _requiredStableFrames || detected == currentPosture) {
      return false;
    }

    currentPosture = detected;
    return _updateStateMachine(detected);
  }

  bool _updateStateMachine(PrayerPosture posture) {
    switch (posture) {
      case PrayerPosture.rukuk:
        _hasRukuk = true;
        _wasInSujud = false;
        break;

      case PrayerPosture.sujud:
        if (_hasRukuk && !_wasInSujud) {
          _sujudCount++;
          _wasInSujud = true;
        }
        break;

      case PrayerPosture.sitting:
        _wasInSujud = false;
        break;

      case PrayerPosture.standing:
        _wasInSujud = false;
        // Jika sudah rukuk dan minimal 2x sujud, lalu berdiri lagi -> rakaat selesai
        if (_hasRukuk && _sujudCount >= 2) {
          _hasRukuk = false;
          _sujudCount = 0;
          if (currentRakaat < targetRakaat) {
            currentRakaat++;
            return true;
          }
        }
        break;

      case PrayerPosture.unknown:
        break;
    }
    return false;
  }

  PrayerPosture _classifyPosture(Pose pose) {
    final leftShoulder = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose.landmarks[PoseLandmarkType.rightShoulder];
    final leftHip = pose.landmarks[PoseLandmarkType.leftHip];
    final rightHip = pose.landmarks[PoseLandmarkType.rightHip];
    final leftKnee = pose.landmarks[PoseLandmarkType.leftKnee];
    final rightKnee = pose.landmarks[PoseLandmarkType.rightKnee];
    final nose = pose.landmarks[PoseLandmarkType.nose];

    if (leftShoulder == null ||
        rightShoulder == null ||
        leftHip == null ||
        rightHip == null ||
        leftKnee == null ||
        rightKnee == null) {
      return PrayerPosture.unknown;
    }

    final shoulderY = (leftShoulder.y + rightShoulder.y) / 2;
    final hipY = (leftHip.y + rightHip.y) / 2;
    final kneeY = (leftKnee.y + rightKnee.y) / 2;

    // Sudut punggung-pinggul-lutut (untuk membedakan berdiri, rukuk, duduk)
    final hipAngle = _calculateAngle(
      (leftShoulder.x + rightShoulder.x) / 2,
      shoulderY,
      (leftHip.x + rightHip.x) / 2,
      hipY,
      (leftKnee.x + rightKnee.x) / 2,
      kneeY,
    );

    // Sujud: kepala (nose) & bahu berada sangat rendah (mendekati atau di bawah tinggi pinggul/lutut)
    if (nose != null && nose.y > hipY - 20 && shoulderY > hipY - 30) {
      return PrayerPosture.sujud;
    }

    // Rukuk: bahu hampir sejajar dengan pinggul (sudut pinggul ~70-125 derajat) dan lutut masih di bawah pinggul
    if (hipAngle >= 65 && hipAngle <= 125 && (kneeY - hipY).abs() > 40) {
      return PrayerPosture.rukuk;
    }

    // Berdiri: sudut pinggul lurus (> 150 derajat) dan bahu jauh di atas pinggul
    if (hipAngle > 150 && shoulderY < hipY - 50) {
      return PrayerPosture.standing;
    }

    // Duduk: pinggul dekat dengan lutut secara vertikal, bahu di atas pinggul
    if ((hipY - kneeY).abs() < 60 && shoulderY < hipY - 30) {
      return PrayerPosture.sitting;
    }

    return PrayerPosture.unknown;
  }

  double _calculateAngle(
    double ax,
    double ay,
    double bx,
    double by,
    double cx,
    double cy,
  ) {
    final radians =
        math.atan2(cy - by, cx - bx) - math.atan2(ay - by, ax - bx);
    var angle = (radians * 180.0 / math.pi).abs();
    if (angle > 180.0) {
      angle = 360.0 - angle;
    }
    return angle;
  }
}
