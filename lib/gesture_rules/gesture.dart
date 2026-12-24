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


/// נקודות היד מגיעות בכיוון החיישן של המצלמה. מסובבים אותן לכיוון שרואים על המסך (זקוף).
/// [rot] = סיבוב התמונה (frameRotationFor: חיישן + כיוון המסך), 0/90/180/270 עם כיוון השעון.
List<Pt> uprightLandmarks(List<Pt> lm, int rot) => switch (rot % 360) {
      90 => [for (final p in lm) Pt(1 - p.y, p.x)],
      180 => [for (final p in lm) Pt(1 - p.x, 1 - p.y)],
      270 => [for (final p in lm) Pt(p.y, 1 - p.x)],
      _ => lm,
    };

/// בכמה מעלות (עם כיוון השעון) לסובב את תמונת החיישן כדי שתהיה זקופה על המסך כפי שהוא עכשיו.
/// [sensor] = sensorOrientation, [displayDeg] = סיבוב המסך ביחס לכיוון הטבעי של המכשיר (0/90/180/270).
/// הנוסחה של אנדרואיד/ML Kit: מצלמה קדמית מוסיפה, אחורית מחסירה. במסך לאורך (0) יוצא בדיוק sensor.
int frameRotationFor(int sensor, int displayDeg, {required bool front}) =>
    front ? (sensor + displayDeg) % 360 : (sensor - displayDeg + 360) % 360;

/// שליטה באצבעות: אצבע אחת או כמה אצבעות מורמות.
enum FingerSign { thumb, pointer, pinky, two, three }

const fingerNames = {
  FingerSign.thumb: 'אגודל למעלה',
  FingerSign.pointer: 'אצבע מורה',
  FingerSign.pinky: 'זרת',
  FingerSign.two: 'שתי אצבעות (✌)',
  FingerSign.three: 'שלוש אצבעות',
};
const fingerEmoji = {FingerSign.thumb: '👍', FingerSign.pointer: '☝', FingerSign.pinky: '🤙', FingerSign.two: '✌', FingerSign.three: '🤟'};

/// אילו אצבעות פרושות: [אגודל, מורה, אמה, קמיצה, זרת]. לא תלוי בסיבוב היד.
List<bool> fingersUp(List<Pt> lm) {
  final wrist = lm[0];
  const tips = [8, 12, 16, 20], pips = [6, 10, 14, 18];
  final fingers = [for (var i = 0; i < 4; i++) lm[tips[i]].dist(wrist) > lm[pips[i]].dist(wrist) * 1.15];
  final palm = lm[9];
  final thumb = lm[4].dist(palm) > lm[2].dist(palm) * 1.1 && lm[4].dist(lm[5]) > lm[3].dist(lm[5]);
  return [thumb, ...fingers];
}

FingerSign? classifyFingers(List<Pt>? lm) {
  if (lm == null || lm.length < 21) return null;
  final u = fingersUp(lm);
  final (t, i, m, r, p) = (u[0], u[1], u[2], u[3], u[4]);
  // "אגודל למעלה" — רק כשהוא באמת מורם מעל פרקי האצבעות. אגודל שמציץ מהצד של אגרוף = אגרוף (עצור).
  if (t && !i && !m && !r && !p) return lm[4].y < lm[5].y - lm[0].dist(lm[9]) * 0.1 ? FingerSign.thumb : null;
  if (i && !m && !r && !p) return FingerSign.pointer;
  if (p && !i && !m && !r) return FingerSign.pinky;
  if (i && m && !r && !p) return FingerSign.two;
  if (i && m && r && !p) return FingerSign.three;
  return null;
}
