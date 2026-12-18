import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';

/// יד זקופה: שורש כף היד למטה (y גדול), אצבעות למעלה.
List<Pt> hand({bool thumb = false, bool index = false, bool middle = false, bool ring = false, bool pinky = false}) {
  final p = List<Pt>.filled(21, const Pt(0.5, 0.5));
  p[0] = const Pt(0.5, 0.9); // שורש
  p[9] = const Pt(0.5, 0.6); // מרכז כף היד
  // אגודל: 2 בסיס, 3 מפרק, 4 קצה
  p[2] = const Pt(0.42, 0.75);
  p[3] = const Pt(0.38, 0.68);
  p[4] = thumb ? const Pt(0.3, 0.55) : const Pt(0.47, 0.62);
  p[5] = const Pt(0.44, 0.62);
  final xs = [0.44, 0.5, 0.56, 0.62];
  final up = [index, middle, ring, pinky];
  for (var i = 0; i < 4; i++) {
    final mcp = 5 + i * 4, pip = 6 + i * 4, tip = 8 + i * 4;
    if (i > 0) p[mcp] = Pt(xs[i], 0.62);
    p[pip] = Pt(xs[i], 0.5);
    p[pip + 1] = Pt(xs[i], up[i] ? 0.42 : 0.56);
    p[tip] = Pt(xs[i], up[i] ? 0.34 : 0.66);
  }
  return p;
}

void main() {
  test('אצבעות', () {
    expect(classifyFingers(hand(index: true)), FingerSign.pointer);
    expect(classifyFingers(hand(index: true, middle: true)), FingerSign.two);
    expect(classifyFingers(hand(index: true, middle: true, ring: true)), FingerSign.three);
    expect(classifyFingers(hand(pinky: true)), FingerSign.pinky);
    expect(classifyFingers(hand(thumb: true)), FingerSign.thumb);
    expect(classifyFingers(hand()), isNull); // אגרוף
    expect(classifyFingers(hand(thumb: true, index: true, middle: true, ring: true, pinky: true)), isNull); // יד פתוחה
  });

  test('סיבוב נקודות היד לכיוון המסך', () {
    final r = uprightLandmarks([const Pt(0.2, 0.1)], 270).single;
    expect(r.x, closeTo(0.1, 1e-9));
    expect(r.y, closeTo(0.8, 1e-9));
    expect(uprightLandmarks([const Pt(0.2, 0.1)], 90).single.x, closeTo(0.9, 1e-9));
    expect(uprightLandmarks([const Pt(0.2, 0.1)], 0).single.x, 0.2);
  });

  test('סיבוב התמונה לפי כיוון המסך (לאורך/לרוחב, קדמית/אחורית)', () {
    // טלפון לאורך: בדיוק כמו החיישן (ההתנהגות הקודמת)
    expect(frameRotationFor(270, 0, front: true), 270);
    expect(frameRotationFor(90, 0, front: false), 90);
    // טלפון/טאבלט לאורך-טבעי שהסתובב לרוחב (90°): התמונה כבר זקופה
    expect(frameRotationFor(270, 90, front: true), 0);
    expect(frameRotationFor(90, 90, front: false), 0);
    // לרוחב לצד השני (270°): הפוך — לכן מסובבים 180
    expect(frameRotationFor(270, 270, front: true), 180);
    expect(frameRotationFor(90, 270, front: false), 180);
    // טאבלט שהטבעי שלו לרוחב (חיישן 0): לרוחב 0, הפוך 180, לאורך 90/270
    expect(frameRotationFor(0, 0, front: true), 0);
    expect(frameRotationFor(0, 180, front: true), 180);
    expect(frameRotationFor(0, 90, front: true), 90);
    expect(frameRotationFor(0, 90, front: false), 270);
  });
}
