import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';

void main() {
  // אדם מול המצלמה (בפיקסלים): כתפיים ב-y=200, ירכיים ב-y=400, רוחב כתפיים 100
  Map<String, Pt> body({Pt? lw, Pt? rw, Pt? lk, Pt? rk}) => {
        'ls': const Pt(350, 200), 'rs': const Pt(250, 200),
        'lh': const Pt(330, 400), 'rh': const Pt(270, 400),
        'lw': lw ?? const Pt(360, 390), 'rw': rw ?? const Pt(240, 390),
        'lk': lk ?? const Pt(330, 520), 'rk': rk ?? const Pt(270, 520),
        'la': const Pt(330, 640), 'ra': const Pt(270, 640),
      };

  test('עומדים רגיל — אין תנועה מיוחדת', () {
    expect(classifyPoseMove(body()), isNull);
  });
  test('ידיים פתוחות לצדדים', () {
    expect(classifyPoseMove(body(lw: const Pt(540, 210), rw: const Pt(60, 205))), PoseMove.armsOpen);
  });
  test('ידיים שלובות', () {
    expect(classifyPoseMove(body(lw: const Pt(270, 280), rw: const Pt(330, 285))), PoseMove.armsCrossed);
  });
  test('הרמת רגל ימין ושמאל', () {
    expect(classifyPoseMove(body(rk: const Pt(270, 420))), PoseMove.rightLeg);
    expect(classifyPoseMove(body(lk: const Pt(330, 420))), PoseMove.leftLeg);
  });
}
