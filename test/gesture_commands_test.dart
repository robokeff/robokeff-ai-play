import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';
import 'package:robokeff_ai_play/vision/vision_hub.dart';

import 'support/rig.dart';

/// הטבלה: כל סימן במצלמה → הפקודה הראשונה שהרובוט מקבל בפועל.
void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  /// סימן → הפקודה הראשונה שהרובוט אמור לקבל.
  final table = <CameraMode, List<(String, VisionResult, String)>>{
    CameraMode.hand: [
      ('יד פתוחה', handFrame(.5), 'drive forward'),
      ('יד לצד שמאל', handFrame(.85), 'turn left 90'),
      ('יד לצד ימין', handFrame(.15), 'turn right 90'),
      ('אצבע מורה', const VisionResult(Gesture.none, finger: FingerSign.pointer), 'drive forward'),
      ('שתי אצבעות', const VisionResult(Gesture.none, finger: FingerSign.two), 'turn right 360'),
      ('אגודל', const VisionResult(Gesture.none, finger: FingerSign.thumb), 'spin left'), // ריקוד
      ('שלוש אצבעות', const VisionResult(Gesture.none, finger: FingerSign.three), 'spin left'), // נפנוף
      ('זרת', const VisionResult(Gesture.none, finger: FingerSign.pinky), 'beep'),
    ],
    CameraMode.face: [
      ('מבט למעלה', faceFrame(pitch: 20), 'drive forward'),
      ('סיבוב ראש שמאלה', faceFrame(yaw: 30), 'turn left 90'),
      ('סיבוב ראש ימינה', faceFrame(yaw: -30), 'turn right 90'),
      ('הטיית ראש שמאלה', faceFrame(lean: 25), 'turn left 90'),
      ('הטיית ראש ימינה', faceFrame(lean: -25), 'turn right 90'),
    ],
    CameraMode.expressions: [
      ('חיוך', expr(smile: .9), 'drive forward'),
      ('קריצה שמאל', expr(l: .1), 'turn left 90'),
      ('קריצה ימין', expr(r: .1), 'turn right 90'),
    ],
    CameraMode.pose: [
      ('ידיים למעלה', pose(lw: const Pt(360, 60), rw: const Pt(240, 60)), 'drive forward'),
      ('יד שמאל לצד', pose(lw: const Pt(500, 205)), 'turn left 90'),
      ('יד ימין לצד', pose(rw: const Pt(100, 205)), 'turn right 90'),
      ('ידיים פתוחות', pose(lw: const Pt(540, 210), rw: const Pt(60, 205)), 'turn right 360'),
      ('הרמת רגל ימין', pose(rk: const Pt(270, 420)), 'turn right 90'),
      ('הרמת רגל שמאל', pose(lk: const Pt(330, 420)), 'turn left 90'),
    ],
    CameraMode.color: [
      ('ירוק', color(0, 200, 0), 'drive forward'),
      ('כחול', color(20, 40, 220), 'turn left 90'),
      ('צהוב', color(230, 220, 20), 'turn right 90'),
      ('כתום', color(255, 130, 0), 'spin left'), // ריקוד
      ('סגול', color(130, 60, 230), 'turn right 360'),
      ('ורוד', color(255, 60, 180), 'spin left'), // נפנוף
      ('תכלת', color(0, 210, 230), 'drive back'),
    ],
    CameraMode.ball: [
      ('כדור באמצע', ball(.5, .05), 'drive forward'),
      ('כדור משמאל', ball(.85, .05), 'spin left'), // היגוי רציף לעבר הכדור
      ('כדור מימין', ball(.15, .05), 'spin right'),
    ],
  };

  for (final e in table.entries) {
    testWidgets('${cameraModes[e.key]!.name}: כל סימן נותן את הפקודה הנכונה', (t) async {
      final rig = Rig(t);
      for (final (name, frame, want) in e.value) {
        await rig.open(e.key);
        await rig.showUntil(frame, () => rig.bot.log.isNotEmpty);
        final m = rig.moves;
        expect(m.isEmpty ? 'כלום' : m.first, want, reason: '$name: $m');
        await rig.close();
      }
    });
  }

}
