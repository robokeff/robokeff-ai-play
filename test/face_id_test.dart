import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/vision/face_id.dart';

Map<String, Pt> face({double eye = 60, double nose = 45, double mouth = 85, double mw = 55, double scale = 1}) => {
      'le': Pt(100 * scale, 100 * scale),
      're': Pt((100 + eye) * scale, 100 * scale),
      'nose': Pt((100 + eye / 2) * scale, (100 + nose) * scale),
      'ml': Pt((100 + eye / 2 - mw / 2) * scale, (100 + mouth) * scale),
      'mr': Pt((100 + eye / 2 + mw / 2) * scale, (100 + mouth) * scale),
    };

void main() {
  test('אותם פנים במרחק אחר מהמצלמה — אותו וקטור', () {
    final a = faceVector(face())!, b = faceVector(face(scale: 1.7))!;
    expect(faceDistance(a, b), lessThan(0.001));
  });

  test('מזהה את האדם הנכון ולא מתבלבל', () {
    final dana = FaceProfile('1', 'דנה', faceVector(face())!);
    final yossi = FaceProfile('2', 'יוסי', faceVector(face(nose: 58, mouth: 100, mw: 48))!);
    final m = matchFace(faceVector(face(scale: 0.8, nose: 46))!, [dana, yossi]);
    expect(m?.$1.name, 'דנה');
    expect(matchFace(faceVector(face(nose: 75, mouth: 130, mw: 30))!, [dana, yossi]), isNull); // זר
  });

  test('שמירה וטעינה', () {
    final f = [FaceProfile('1', 'דנה', [0.7, 1.4, 0.9, 0.7, -1, -1])];
    expect(decodeFaces(encodeFaces(f)).single.name, 'דנה');
    expect(f.single.card.code, 'face:1');
  });
}
