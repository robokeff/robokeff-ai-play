import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';

/// תמונת YUV בצבע אחיד, עם כתם אופציונלי.
YuvFrame solid(int w, int h, (int, int, int) yuv, {(int, int, int)? spot, double spotX = 0.5, double spotR = 0}) {
  final y = List<int>.filled(w * h, yuv.$1);
  final u = List<int>.filled((w ~/ 2) * (h ~/ 2), yuv.$2);
  final v = List<int>.filled((w ~/ 2) * (h ~/ 2), yuv.$3);
  if (spot != null) {
    for (var yy = 0; yy < h; yy++) {
      for (var x = 0; x < w; x++) {
        final dx = x / w - spotX, dy = yy / h - 0.5;
        if (dx * dx + dy * dy < spotR * spotR) {
          y[yy * w + x] = spot.$1;
          u[(yy ~/ 2) * (w ~/ 2) + x ~/ 2] = spot.$2;
          v[(yy ~/ 2) * (w ~/ 2) + x ~/ 2] = spot.$3;
        }
      }
    }
  }
  return YuvFrame(w, h, y, u, v, yRow: w, uvRow: w ~/ 2, uvPixel: 1);
}

// ערכי YUV בקירוב לצבעים טהורים
const red = (82, 90, 240), green = (145, 54, 34), blue = (41, 240, 110), yellow = (210, 16, 146), gray = (126, 128, 128);

void main() {
  group('צבעים', () {
    test('ירוק = קדימה', () => expect(colorToGesture(classifyColor(0, 200, 0)), Gesture.openHand));
    test('אדום = עצור', () => expect(colorToGesture(classifyColor(220, 20, 20)), Gesture.fist));
    test('כחול = שמאלה', () => expect(colorToGesture(classifyColor(20, 40, 220)), Gesture.handLeft));
    test('צהוב = ימינה', () => expect(colorToGesture(classifyColor(230, 220, 20)), Gesture.handRight));
    test('אפור לא מזיז', () => expect(classifyColor(128, 128, 128), CardColor.none));
    test('חשוך לא מזיז', () => expect(classifyColor(20, 5, 5), CardColor.none));
    test('ממוצע מרכז מתמונת YUV', () {
      expect(classifyColor(centerColor(solid(64, 48, green)).$1, centerColor(solid(64, 48, green)).$2, centerColor(solid(64, 48, green)).$3), CardColor.green);
      final (r, g, b) = centerColor(solid(64, 48, red));
      expect(classifyColor(r, g, b), CardColor.red);
      final (r2, g2, b2) = centerColor(solid(64, 48, blue));
      expect(classifyColor(r2, g2, b2), CardColor.blue);
      final (r3, g3, b3) = centerColor(solid(64, 48, yellow));
      expect(classifyColor(r3, g3, b3), CardColor.yellow);
    });
  });

  group('כדור', () {
    test('אין כדור', () => expect(findBall(solid(80, 60, gray)), isNull));
    test('כדור באמצע = קדימה', () {
      final b = findBall(solid(80, 60, gray, spot: red, spotX: 0.5, spotR: 0.15));
      expect(ballToGesture(b, mirrored: false), Gesture.openHand);
    });
    test('כדור בצד ימין = ימינה', () {
      final b = findBall(solid(80, 60, gray, spot: red, spotX: 0.85, spotR: 0.12));
      expect(ballToGesture(b, mirrored: false), Gesture.handRight);
    });
    test('כדור קרוב מאוד = עצור', () {
      final b = findBall(solid(80, 60, gray, spot: red, spotX: 0.5, spotR: 0.45));
      expect(ballToGesture(b, mirrored: false), Gesture.fist);
    });
  });

  group('כדור בכל צבע + צבע הכדור', () {
    test('כדור כחול מזוהה, והצבע שלו כחול', () {
      final b = findColoredBall(solid(80, 60, gray, spot: blue, spotX: 0.5, spotR: 0.15))!;
      expect(b.b, greaterThan(b.r));
      expect(b.b, greaterThan(b.g));
      expect(ballToGesture((b.cx, b.area), mirrored: false), Gesture.openHand);
    });
    test('כדור ירוק משמאל = שמאלה', () {
      final b = findColoredBall(solid(80, 60, gray, spot: green, spotX: 0.15, spotR: 0.12))!;
      expect(b.g, greaterThan(b.r));
      expect(ballToGesture((b.cx, b.area), mirrored: false), Gesture.handLeft);
    });
    test('צבע ARGB אטום', () => expect(const BallInfo(0.5, 0.1, 255, 0, 0).argb, 0xFFFF0000));
  });

  group('מעקב אחרי צבע מסוים', () {
    /// שני כתמים: אדום משמאל וכחול מימין
    YuvFrame two() {
      final f = solid(80, 60, gray, spot: red, spotX: 0.2, spotR: 0.12);
      final g = solid(80, 60, gray, spot: blue, spotX: 0.8, spotR: 0.12);
      for (var i = 0; i < f.y.length; i++) {
        if (g.y[i] != gray.$1) f.y[i] = g.y[i];
      }
      for (var i = 0; i < f.u.length; i++) {
        if (g.u[i] != gray.$2) {
          f.u[i] = g.u[i];
          f.v[i] = g.v[i];
        }
      }
      return f;
    }

    test('מוצא רק את הצבע שבחרו', () {
      final f = two();
      final bRed = findColorBlob(f, hue: followColors['red']!.$2)!;
      final bBlue = findColorBlob(f, hue: followColors['blue']!.$2)!;
      expect(bRed.cx, lessThan(0.35));
      expect(bBlue.cx, greaterThan(0.65));
      expect(bRed.cy, closeTo(0.5, 0.1));
      expect(findColorBlob(f, hue: followColors['green']!.$2), isNull);
    });

    test('היגוי: כדור מימין → פונים ימינה; קטן → מתקרבים; בגודל היעד → עומדים', () {
      final (l, r) = followDrive(0.9, 0.08);
      expect(l, greaterThan(r)); // ימינה
      final (l2, r2) = followDrive(0.5, 0.02);
      expect(l2, greaterThan(0.5));
      expect(r2, greaterThan(0.5)); // קדימה
      final (l3, r3) = followDrive(0.5, 0.08);
      expect((l3, r3), (0.0, 0.0)); // עומדים
      final (l4, r4) = followDrive(0.5, 0.2);
      expect(l4, lessThan(0)); // קרוב מדי — נסוגים
      expect(r4, lessThan(0));
    });

  });

  group('פנים והבעות', () {
    test('ראש ישר = לא זז', () => expect(classifyFace(roll: 0, pitch: 0, mirrored: false), Gesture.none));
    test('מבט למעלה = קדימה', () => expect(classifyFace(roll: 0, pitch: 20, mirrored: false), Gesture.openHand));
    test('הטיה = פנייה', () {
      expect(classifyFace(roll: 25, pitch: 0, mirrored: false), Gesture.handRight);
      expect(classifyFace(roll: -25, pitch: 0, mirrored: false), Gesture.handLeft);
    });
    test('מראה הופכת צדדים', () => expect(classifyFace(roll: 25, pitch: 0), Gesture.handLeft));
    test('מבט למטה = עצור', () => expect(classifyFace(roll: 0, pitch: -25), Gesture.fist));
    test('סיבוב ראש = פנייה', () {
      expect(classifyFace(roll: 0, pitch: 0, yaw: 30, mirrored: false), Gesture.handRight);
      expect(classifyFace(roll: 0, pitch: 0, yaw: -30, mirrored: false), Gesture.handLeft);
      expect(classifyFace(roll: 0, pitch: 0, yaw: 30), Gesture.handLeft); // מראה
      expect(classifyFace(roll: 0, pitch: 0, yaw: 8, mirrored: false), Gesture.none); // תזוזה קטנה — לא זז
    });
    test('חיוך = קדימה', () => expect(classifyExpression(smile: 0.9, leftEye: 0.9, rightEye: 0.9), Gesture.openHand));
    test('עיניים עצומות = עצור', () => expect(classifyExpression(smile: 0.9, leftEye: 0.1, rightEye: 0.1), Gesture.fist));
    test('קריצה = פנייה', () => expect(classifyExpression(leftEye: 0.1, rightEye: 0.9), Gesture.handLeft));
    test('פנים רגילות = כלום', () => expect(classifyExpression(smile: 0.1, leftEye: 0.9, rightEye: 0.9), Gesture.none));
  });

  group('גוף', () {
    const ls = Pt(200, 300), rs = Pt(100, 300);
    test('שתי ידיים למעלה = קדימה', () {
      expect(classifyPose(lWrist: const Pt(210, 150), rWrist: const Pt(90, 150), lShoulder: ls, rShoulder: rs), Gesture.openHand);
    });
    test('ידיים למטה = עצור', () {
      expect(classifyPose(lWrist: const Pt(210, 450), rWrist: const Pt(90, 450), lShoulder: ls, rShoulder: rs), Gesture.fist);
    });
    test('יד אחת לצד = פנייה', () {
      expect(classifyPose(lWrist: const Pt(350, 310), rWrist: const Pt(90, 450), lShoulder: ls, rShoulder: rs), Gesture.handLeft);
      expect(classifyPose(lWrist: const Pt(210, 450), rWrist: const Pt(-50, 310), lShoulder: ls, rShoulder: rs), Gesture.handRight);
    });
    test('חסרות נקודות = כלום', () => expect(classifyPose(lShoulder: ls, rShoulder: rs), Gesture.none));
  });

  group('קפיצה', () {
    test('סופר כל קפיצה פעם אחת', () {
      final j = JumpDetector();
      var landed = 0;
      for (var rep = 0; rep < 3; rep++) {
        for (final y in const <double>[500, 500, 500, 440, 420, 430, 480, 500, 500]) {
          if (j.update(hipY: y, shoulderWidth: 100)) landed++;
        }
      }
      expect(landed, 3);
      expect(j.jumps, 3);
    });
    test('תזוזה קטנה איננה קפיצה', () {
      final j = JumpDetector();
      for (final y in const <double>[500, 495, 490, 495, 500]) {
        expect(j.update(hipY: y, shoulderWidth: 100), isFalse);
      }
    });
  });

  group('כרטיסים', () {
    test('כרטיסי Robokeff', () {
      expect(cardToGesture('ROBOKEFF:FORWARD'), Gesture.openHand);
      expect(cardToGesture('robokeff:stop'), Gesture.fist);
      expect(cardToGesture('ROBOKEFF:LEFT'), Gesture.handLeft);
      expect(cardToGesture('ROBOKEFF:RIGHT'), Gesture.handRight);
    });
    test('QR זר לא מזיז', () {
      expect(cardToGesture('https://example.com'), Gesture.none);
      expect(cardToGesture(null), Gesture.none);
    });
  });

  test('לכל מצב יש הסבר בעברית', () {
    for (final m in CameraMode.values) {
      expect(cameraModes[m], isNotNull);
      expect(cameraModes[m]!.rules, isNotEmpty);
    }
  });
}
