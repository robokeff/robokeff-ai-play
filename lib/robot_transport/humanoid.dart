import 'dart:math' as math;

import '../game_engine/actions.dart';

/// דמות אדם וירטואלית: הולכת ימינה ושמאלה בזירה, מזיזה ידיים, רגליים וראש.
/// כשהיא מגיעה לקצה — מסתובבת וחוזרת פנימה, כדי שלא תיתקע.
class Humanoid {
  /// מיקום אופקי בזירה (0..1) וכיוון הפנים: 1 = ימינה, -1 = שמאלה.
  double x = 0.5;
  int facing = 1;
  bool walking = false;
  bool backwards = false; // הולכת אחורה בלי להסתובב
  DateTime? _walkUntil;

  /// זוויות ברדיאנים מהמצב "יד למטה" (0) עד "יד למעלה" (π).
  double armL = 0.2, armR = 0.2;
  double head = 0; // הטיית ראש -0.5..0.5
  double jumpY = 0; // גובה קפיצה (0..1)
  double legPhase = 0;
  double spinAngle = 0;

  RobotAction? _action;
  double _actionT = 0; // שניות מתחילת הפעולה
  double get _actionLen => (actionInfo[_action]?.ms ?? 0) / 1000;

  /// מחקה ידיים של הילד (במצב גוף). null = לא מחקה.
  double? mimicL, mimicR;
  double? mimicHead;

  int turnsAtEdge = 0;
  static const minX = 0.1, maxX = 0.9, speed = 0.22; // יחידות זירה לשנייה

  RobotAction? get currentAction => _action;
  bool get busy => _action != null;

  /// הולכת לכיוון [dir] (-1 שמאלה, 1 ימינה, 0 = לכיוון הפנים) לזמן מוגבל.
  void walk(int dir, {Duration max = const Duration(milliseconds: 1200)}) {
    backwards = false;
    if (dir != 0) facing = dir;
    walking = true;
    _walkUntil = DateTime.now().add(max);
  }

  /// הליכה אחורה — הפנים נשארות לאותו כיוון.
  void walkBack({Duration max = const Duration(milliseconds: 1200)}) {
    walk(0, max: max);
    backwards = true;
  }

  void stand() {
    backwards = false;
    walking = false;
    _walkUntil = null;
  }

  void play(RobotAction a) {
    switch (a) {
      case RobotAction.forward:
        walk(0, max: Duration(milliseconds: actionInfo[a]!.ms));
      case RobotAction.backward:
        walkBack(max: Duration(milliseconds: actionInfo[a]!.ms));
      case RobotAction.left:
        walk(-1, max: Duration(milliseconds: actionInfo[a]!.ms));
      case RobotAction.right:
        walk(1, max: Duration(milliseconds: actionInfo[a]!.ms));
      case RobotAction.stop:
        stand();
      case RobotAction.left90 || RobotAction.left45:
        walk(-1, max: Duration(milliseconds: actionInfo[a]!.ms));
      case RobotAction.right90 || RobotAction.right45:
        walk(1, max: Duration(milliseconds: actionInfo[a]!.ms));
      case RobotAction.straightSync:
        walk(0, max: Duration(milliseconds: actionInfo[a]!.ms));
      default:
        stand();
        _action = a;
        _actionT = 0;
    }
  }

  void reset() {
    x = 0.5;
    facing = 1;
    stand();
    _action = null;
    armL = armR = 0.2;
    head = jumpY = spinAngle = 0;
  }

  /// מתקדם בזמן. מחזיר 'edge' כשהסתובבה בקצה.
  String? step(Duration dt, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final s = dt.inMicroseconds / 1e6;
    String? event;

    final until = _walkUntil;
    if (until != null && t.isAfter(until)) stand();

    if (walking) {
      x += (backwards ? -facing : facing) * speed * (backwards ? 0.6 : 1) * s;
      legPhase += s * 9;
      if (x > maxX || x < minX) {
        x = x.clamp(minX, maxX).toDouble();
        if (backwards) {
          stand(); // אחורה עד הקיר — עוצרת
        } else {
          facing = -facing; // מסתובבת וחוזרת פנימה
        }
        turnsAtEdge++;
        event = 'edge';
      }
    } else {
      legPhase *= 0.8;
    }

    // ברירת מחדל: ידיים מתנדנדות בהליכה
    var aL = walking ? 0.25 + 0.35 * math.sin(legPhase) : 0.2;
    var aR = walking ? 0.25 - 0.35 * math.sin(legPhase) : 0.2;
    var h = 0.0, jy = 0.0, spin = 0.0;

    final a = _action;
    if (a != null) {
      _actionT += s;
      final p = (_actionT / _actionLen).clamp(0.0, 1.0);
      switch (a) {
        case RobotAction.wave:
          aR = 2.6 + 0.35 * math.sin(_actionT * 14);
        case RobotAction.armsUp:
          aL = aR = math.pi * 0.92;
        case RobotAction.jump:
          jy = math.sin(p * math.pi);
          aL = aR = 1.2 + jy;
        case RobotAction.dance:
          aL = 1.6 + math.sin(_actionT * 8);
          aR = 1.6 - math.sin(_actionT * 8);
          h = 0.3 * math.sin(_actionT * 8);
          legPhase += s * 6;
        case RobotAction.spin:
          spin = p * 2 * math.pi;
          aL = aR = 1.5;
        case RobotAction.nod:
          h = 0.25 * math.sin(p * 4 * math.pi);
        case RobotAction.beep:
          aL = 0.9;
        default:
          break;
      }
      if (_actionT >= _actionLen) _action = null;
    }

    armL = mimicL ?? aL;
    armR = mimicR ?? aR;
    head = mimicHead ?? h;
    jumpY = jy;
    spinAngle = spin;
    return event;
  }
}
