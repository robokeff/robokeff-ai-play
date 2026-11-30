import 'dart:math' as math;

/// מחוות שהמערכת מזהה ממסגרת אחת.
enum Gesture { none, openHand, fist, handLeft, handRight }

/// פקודות לרובוט. אין תלות בפרוטוקול BLE.
enum RobotCommand { forward, backward, stop, turnLeft, turnRight }

/// נקודת ציון מנורמלת (0..1) כמו ב-MediaPipe.
class Pt {
  final double x, y;
  const Pt(this.x, this.y);
  double dist(Pt o) => math.sqrt((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y));
}

/// מיפוי ניתן לשינוי: מחווה → פקודה.
class GestureMapping {
  final Map<Gesture, RobotCommand> map;
  const GestureMapping(this.map);

  static const standard = GestureMapping({
    Gesture.openHand: RobotCommand.forward,
    Gesture.fist: RobotCommand.stop,
    Gesture.handLeft: RobotCommand.turnLeft,
    Gesture.handRight: RobotCommand.turnRight,
  });

  RobotCommand? commandFor(Gesture g) => map[g];

  GestureMapping withChange(Gesture g, RobotCommand c) => GestureMapping({...map, g: c});
}

/// מסווג מחווה מ-21 נקודות יד (אינדקסים של MediaPipe).
class HandClassifier {
  /// [mirrored] — במצלמה קדמית התמונה הפוכה, ולכן ימין ושמאל מתהפכים.
  final bool mirrored;
  final double sideZone; // 0.3 → שליש שמאלי/ימני של התמונה
  const HandClassifier({this.mirrored = true, this.sideZone = 0.3});

  static const _tips = [8, 12, 16, 20];
  static const _pips = [6, 10, 14, 18];

  /// כמה מארבע האצבעות (לא כולל אגודל) פרושות.
  int extendedFingers(List<Pt> lm) {
    final wrist = lm[0];
    var n = 0;
    for (var i = 0; i < 4; i++) {
      if (lm[_tips[i]].dist(wrist) > lm[_pips[i]].dist(wrist) * 1.15) n++;
    }
    return n;
  }

  Gesture classify(List<Pt>? lm) {
    if (lm == null || lm.length < 21) return Gesture.none;
    final ext = extendedFingers(lm);
    if (ext <= 1) return Gesture.fist;
    if (ext < 4) return Gesture.none; // מצב ביניים — לא בטוח, לא מזיזים
    var cx = lm[9].x; // מרכז כף היד
    if (mirrored) cx = 1 - cx;
    if (cx < sideZone) return Gesture.handLeft;
    if (cx > 1 - sideZone) return Gesture.handRight;
    return Gesture.openHand;
  }
}
