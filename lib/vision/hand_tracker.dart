import 'dart:async';

import 'package:camera/camera.dart';
import 'package:hand_landmarker/hand_landmarker.dart';

import '../gesture_rules/gesture.dart';

/// מצלמה + זיהוי יד על המכשיר. אין שמירה ואין שליחה של תמונות.
class HandTracker {
  CameraController? controller;
  HandLandmarkerPlugin? _plugin;
  StreamSubscription<List<Hand>>? _sub;
  final _hands = StreamController<List<Pt>?>.broadcast();
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  bool get ready => controller?.value.isInitialized ?? false;
  bool frontCamera = true;

  /// נקודות היד הראשונה (או null כשאין יד), בערך 15 פעמים בשנייה.
  Stream<List<Pt>?> get hands => _hands.stream;

  Future<void> start() async {
    final cams = await availableCameras();
    if (cams.isEmpty) throw Exception('לא נמצאה מצלמה');
    final cam = cams.firstWhere((c) => c.lensDirection == CameraLensDirection.front, orElse: () => cams.first);
    frontCamera = cam.lensDirection == CameraLensDirection.front;
    final c = CameraController(cam, ResolutionPreset.medium, enableAudio: false, imageFormatGroup: ImageFormatGroup.yuv420);
    await c.initialize();
    controller = c;

    _plugin = HandLandmarkerPlugin.create(
      numHands: 1,
      minHandDetectionConfidence: 0.6,
      delegate: HandLandmarkerDelegate.cpu,
    );
    _sub = _plugin!.landmarkStream.listen((list) {
      if (list.isEmpty) {
        _hands.add(null);
      } else {
        _hands.add(list.first.landmarks.map((l) => Pt(l.x, l.y)).toList());
      }
    });

    await c.startImageStream((image) {
      final now = DateTime.now();
      if (now.difference(_lastFrame).inMilliseconds < 66) return;
      _lastFrame = now;
      _plugin?.processFrame(image, c.description.sensorOrientation);
    });
  }

  Future<void> stop() async {
    final c = controller;
    controller = null;
    try {
      if (c != null && c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    await _sub?.cancel();
    _sub = null;
    _plugin?.dispose();
    _plugin = null;
    await c?.dispose();
  }

  void dispose() {
    stop();
    _hands.close();
  }
}
