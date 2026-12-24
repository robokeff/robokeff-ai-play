import 'dart:typed_data';
import 'dart:math' as math;

import '../gesture_rules/gesture.dart';
import 'cards.dart';

/// מצבי מצלמה. כל מצב מוציא אותן "כוונות" כמו היד:
/// openHand = קדימה, fist = עצור, handLeft/handRight = פנייה.
enum CameraMode { hand, face, expressions, pose, jump, color, cards, ball, faceId }

class CameraModeInfo {
  final String name;
  final String hint;
  final List<(String, String)> rules; // מה רואים → מה הרובוט עושה
  const CameraModeInfo(this.name, this.hint, this.rules);
}

const cameraModes = <CameraMode, CameraModeInfo>{
  CameraMode.hand: CameraModeInfo('יד', 'הראו כף יד למצלמה', [('יד פתוחה', 'קדימה'), ('אגרוף', 'עצור'), ('יד בצד שמאל/ימין', 'שמאלה/ימינה 90°')]),
  CameraMode.face: CameraModeInfo('פנים', 'הסתכלו למצלמה', [('מבט למעלה', 'קדימה'), ('סיבוב או הטיית ראש', 'פנייה'), ('הסתכלות למטה', 'עצור'), ('ראש ישר', 'לא זז')]),
  CameraMode.expressions: CameraModeInfo('הבעות', 'חייכו למצלמה', [('חיוך', 'קדימה'), ('עיניים עצומות', 'עצור'), ('קריצה', 'פנייה')]),
  CameraMode.pose: CameraModeInfo('גוף', 'עמדו רחוק כך שכל הגוף בתמונה (גם הרגליים)', [('שתי ידיים למעלה', 'קדימה'), ('יד אחת לצד', 'פנייה'), ('ידיים למטה', 'עצור'), ('ידיים פתוחות 180°', 'סיבוב'), ('ידיים שלובות', 'עצור'), ('הרמת רגל ימין/שמאל', 'ימינה/שמאלה')]),
  CameraMode.jump: CameraModeInfo('קפיצה', 'עמדו רחוק וקפצו במקום', [('קפיצה', 'דהירה קצרה'), ('עומדים', 'עצור')]),
  CameraMode.color: CameraModeInfo('צבעים', 'הראו כרטיס צבעוני במרכז המסך', [('ירוק', 'קדימה'), ('אדום', 'עצור'), ('כחול', 'שמאלה'), ('צהוב', 'ימינה'), ('כל צבע', 'הרובוט נצבע בו')]),
  CameraMode.cards: CameraModeInfo('כרטיסים', 'הראו כרטיס Robokeff עם קוד QR', [('תמרורים', 'עצור, סע, פנה'), ('מספרים', 'צעדים קדימה'), ('צורות', 'נוסע בצורה'), ('חיות ודמויות', 'תנועה מיוחדת')]),
  CameraMode.faceId: CameraModeInfo('מי זה?', 'הסתכלו ישר למצלמה — הרובוט מזהה מי אתם', [('פנים מוכרות', 'הפעולה של אותו אדם'), ('פנים חדשות', 'מלמדים בכפתור "+ פנים"')]),
  CameraMode.ball: CameraModeInfo('כדור', 'הראו כדור צבעוני', [('כדור באמצע', 'קדימה'), ('כדור בצד', 'פנייה'), ('כדור קרוב מאוד', 'עצור')]),
};

// ---------------- צבע ----------------

/// YUV (BT.601) → RGB, 0..255.
(int, int, int) yuvToRgb(int y, int u, int v) {
  final c = y - 16, d = u - 128, e = v - 128;
  int clamp(double x) => x < 0 ? 0 : (x > 255 ? 255 : x.round());
  return (clamp(1.164 * c + 1.596 * e), clamp(1.164 * c - 0.392 * d - 0.813 * e), clamp(1.164 * c + 2.017 * d));
}

/// גוון (0..360), רוויה ובהירות (0..1).
(double, double, double) rgbToHsv(int r, int g, int b) {
  final rf = r / 255, gf = g / 255, bf = b / 255;
  final mx = math.max(rf, math.max(gf, bf)), mn = math.min(rf, math.min(gf, bf));
  final d = mx - mn;
  var h = 0.0;
  if (d > 0) {
    if (mx == rf) {
      h = 60 * (((gf - bf) / d) % 6);
    } else if (mx == gf) {
      h = 60 * ((bf - rf) / d + 2);
    } else {
      h = 60 * ((rf - gf) / d + 4);
    }
  }
  if (h < 0) h += 360;
  return (h, mx == 0 ? 0 : d / mx, mx);
}

enum CardColor { none, red, yellow, green, blue }

CardColor classifyColor(int r, int g, int b) {
  final (h, s, v) = rgbToHsv(r, g, b);
  if (s < 0.35 || v < 0.2) return CardColor.none;
  if (h < 18 || h >= 335) return CardColor.red;
  if (h >= 40 && h < 70) return CardColor.yellow;
  if (h >= 75 && h < 165) return CardColor.green;
  if (h >= 190 && h < 255) return CardColor.blue;
  return CardColor.none;
}

Gesture colorToGesture(CardColor c) => switch (c) {
      CardColor.green => Gesture.openHand,
      CardColor.red => Gesture.fist,
      CardColor.blue => Gesture.handLeft,
      CardColor.yellow => Gesture.handRight,
      CardColor.none => Gesture.none,
    };

/// תמונת YUV420 מינימלית (לא תלויה ב-camera) כדי שאפשר לבדוק אותה.
class YuvFrame {
  final int width, height;
  final List<int> y, u, v;
  final int yRow, uvRow, uvPixel;
  const YuvFrame(this.width, this.height, this.y, this.u, this.v, {required this.yRow, required this.uvRow, required this.uvPixel});

  /// באייפון המצלמה נותנת BGRA — ממירים ל-YUV (U/V בחצי רזולוציה) כדי שכל זיהוי הצבעים יעבוד אותו דבר.
  factory YuvFrame.fromBgra(Uint8List b, int w, int h, int bytesPerRow) {
    final y = Uint8List(w * h);
    final cw = (w + 1) >> 1, ch = (h + 1) >> 1;
    final u = Uint8List(cw * ch), v = Uint8List(cw * ch);
    for (var r = 0; r < h; r++) {
      final row = r * bytesPerRow;
      for (var c = 0; c < w; c++) {
        final i = row + c * 4;
        final bb = b[i], gg = b[i + 1], rr = b[i + 2];
        y[r * w + c] = ((77 * rr + 150 * gg + 29 * bb) >> 8).clamp(0, 255);
        if ((r & 1) == 0 && (c & 1) == 0) {
          final k = (r >> 1) * cw + (c >> 1);
          u[k] = (((-43 * rr - 85 * gg + 128 * bb) >> 8) + 128).clamp(0, 255);
          v[k] = (((128 * rr - 107 * gg - 21 * bb) >> 8) + 128).clamp(0, 255);
        }
      }
    }
    return YuvFrame(w, h, y, u, v, yRow: w, uvRow: cw, uvPixel: 1);
  }

  (int, int, int) rgbAt(int x, int yy) {
    final yi = yy * yRow + x;
    final ci = (yy >> 1) * uvRow + (x >> 1) * uvPixel;
    return yuvToRgb(y[yi], u[ci], v[ci]);
  }
}

/// ממוצע צבע במרכז התמונה (40% מהרוחב והגובה), בדגימה דלילה.
(int, int, int) centerColor(YuvFrame f, {double box = 0.4, int step = 6}) {
  final x0 = (f.width * (1 - box) / 2).round(), x1 = (f.width * (1 + box) / 2).round();
  final y0 = (f.height * (1 - box) / 2).round(), y1 = (f.height * (1 + box) / 2).round();
  var r = 0, g = 0, b = 0, n = 0;
  for (var yy = y0; yy < y1; yy += step) {
    for (var x = x0; x < x1; x += step) {
      final (pr, pg, pb) = f.rgbAt(x, yy);
      r += pr;
      g += pg;
      b += pb;
      n++;
    }
  }
  return n == 0 ? (0, 0, 0) : (r ~/ n, g ~/ n, b ~/ n);
}

/// כדור שזוהה: מרכז (x 0..1), גודל (חלק מהתמונה) וצבע ממוצע.
class BallInfo {
  final double cx, area;
  final int r, g, b;
  final double cy; // 0..1 (למטה = 1)
  const BallInfo(this.cx, this.area, this.r, this.g, this.b, {this.cy = 0.5});
  int get argb => 0xFF000000 | (r << 16) | (g << 8) | b;
}

/// מוצא כדור צבעוני בכל צבע: הגוון הרווי השכיח ביותר בתמונה (לפחות 1% ממנה).
BallInfo? findColoredBall(YuvFrame f, {int step = 8}) {
  final bins = List.generate(12, (_) => <(int, int, int, int)>[]); // 12 גוונים × 30°
  var total = 0;
  for (var yy = 0; yy < f.height; yy += step) {
    for (var x = 0; x < f.width; x += step) {
      total++;
      final (r, g, b) = f.rgbAt(x, yy);
      final (h, s, v) = rgbToHsv(r, g, b);
      if (s > 0.5 && v > 0.3) bins[(h ~/ 30) % 12].add((x, r, g, b));
    }
  }
  if (total == 0) return null;
  var best = 0;
  for (var i = 1; i < 12; i++) {
    if (bins[i].length > bins[best].length) best = i;
  }
  final px = bins[best];
  if (px.length / total < 0.01) return null;
  var sx = 0.0, sr = 0, sg = 0, sb = 0;
  for (final (x, r, g, b) in px) {
    sx += x;
    sr += r;
    sg += g;
    sb += b;
  }
  final n = px.length;
  return BallInfo(sx / n / f.width, n / total, sr ~/ n, sg ~/ n, sb ~/ n);
}

/// צבעים למעקב: גוון (0–360). null = הצבע הבולט ביותר בתמונה.
const followColors = <String, (String, double?, int)>{
  'auto': ('הכי בולט', null, 0xFF9CA3AF),
  'red': ('אדום', 0, 0xFFEF4444),
  'orange': ('כתום', 28, 0xFFF97316),
  'yellow': ('צהוב', 55, 0xFFEAB308),
  'green': ('ירוק', 125, 0xFF22C55E),
  'cyan': ('תכלת', 185, 0xFF06B6D4),
  'blue': ('כחול', 222, 0xFF3B82F6),
  'purple': ('סגול', 272, 0xFF8B5CF6),
  'pink': ('ורוד', 322, 0xFFEC4899),
};

double hueDistance(double a, double b) {
  final d = (a - b).abs() % 360;
  return d > 180 ? 360 - d : d;
}

/// מוצא כתם בצבע מסוים (גוון ±[tolerance]) — כדור או קובייה. מחזיר מרכז (x,y), גודל וצבע ממוצע.
/// כשאין [hue] — הצבע הבולט ביותר (כמו findColoredBall). הקואורדינטות לפי תמונת החיישן.
BallInfo? findColorBlob(YuvFrame f, {double? hue, double tolerance = 20, int step = 8}) {
  if (hue == null) {
    final b = findColoredBall(f, step: step);
    if (b == null) return null;
    // מרכז אנכי לפי אותו גוון
    final h0 = rgbToHsv(b.r, b.g, b.b).$1;
    return findColorBlob(f, hue: h0, tolerance: 25, step: step);
  }
  var total = 0, n = 0;
  var sx = 0.0, sy = 0.0;
  var sr = 0, sg = 0, sb = 0;
  for (var yy = 0; yy < f.height; yy += step) {
    for (var x = 0; x < f.width; x += step) {
      total++;
      final (r, g, b) = f.rgbAt(x, yy);
      final (h, s, v) = rgbToHsv(r, g, b);
      if (s > 0.42 && v > 0.22 && hueDistance(h, hue) <= tolerance) {
        n++;
        sx += x;
        sy += yy;
        sr += r;
        sg += g;
        sb += b;
      }
    }
  }
  if (total == 0 || n / total < 0.006) return null;
  return BallInfo(sx / n / f.width, n / total, sr ~/ n, sg ~/ n, sb ~/ n, cy: sy / n / f.height);
}

/// מעקב: מהיר לגלגל שמאל/ימין (-1..1). הכדור בצד → פונים אליו; קטן → מתקרבים; גדול מאוד → נסוגים מעט.
/// [cx] כפי שרואים על המסך (0 שמאל, 1 ימין). [targetArea] = הגודל שבו עוצרים.
(double, double) followDrive(double cx, double area, {double targetArea = 0.08}) {
  final turn = ((cx - 0.5) * 2.2).clamp(-0.8, 0.8).toDouble();
  var fwd = ((targetArea - area) / targetArea).clamp(-0.5, 1.0).toDouble();
  if ((area - targetArea).abs() < targetArea * 0.25) fwd = 0; // קרוב מספיק — עומדים
  if (turn.abs() > 0.45) fwd *= 0.4; // פנייה חדה — קודם מסתובבים
  var l = fwd + turn, r = fwd - turn;
  final m = math.max(1.0, math.max(l.abs(), r.abs()));
  l /= m;
  r /= m;
  return (l, r);
}

/// תאימות לאחור: מרכז וגודל בלבד.
(double, double)? findBall(YuvFrame f, {int step = 8}) {
  final b = findColoredBall(f, step: step);
  return b == null ? null : (b.cx, b.area);
}

Gesture ballToGesture((double, double)? ball, {bool mirrored = true}) {
  if (ball == null) return Gesture.none;
  var (cx, area) = ball;
  if (mirrored) cx = 1 - cx;
  if (area > 0.18) return Gesture.fist;
  if (cx < 0.35) return Gesture.handLeft;
  if (cx > 0.65) return Gesture.handRight;
  return Gesture.openHand;
}

// ---------------- פנים ----------------

/// הטיית הראש לפי שתי העיניים (מעלות). חיובי = הראש נוטה לצד ימין של התמונה. לא תלוי בסימן שהספרייה מחזירה.
double? leanFromEyes(Pt? a, Pt? b) {
  if (a == null || b == null) return null;
  final (l, r) = a.x <= b.x ? (a, b) : (b, a);
  if (r.x - l.x < 1e-6) return null;
  return math.atan2(r.y - l.y, r.x - l.x) * 180 / math.pi;
}

/// תנועות ראש: [yaw] סיבוב ימינה/שמאלה (headEulerAngleY), [roll] הטיה לצד ימין של התמונה (leanFromEyes), [pitch] הרמה/הורדה (X).
Gesture classifyFace({required double roll, required double pitch, double yaw = 0, bool mirrored = true}) {
  if (pitch < -15) return Gesture.fist; // מסתכלים למטה = עצור
  final y = mirrored ? -yaw : yaw;
  final r = mirrored ? -roll : roll;
  // סיבוב ראש קודם (התנועה הטבעית), ואז הטיה
  if (y.abs() >= 18) return y > 0 ? Gesture.handRight : Gesture.handLeft;
  if (r > 15) return Gesture.handRight;
  if (r < -15) return Gesture.handLeft;
  if (pitch > 12) return Gesture.openHand; // מבט למעלה = קדימה
  return Gesture.none; // ראש ישר = הרובוט לא זז
}

Gesture classifyExpression({double? smile, double? leftEye, double? rightEye}) {
  final l = leftEye ?? 1, r = rightEye ?? 1;
  if (l < 0.25 && r < 0.25) return Gesture.fist;
  if (l < 0.25 && r > 0.6) return Gesture.handLeft; // קריצה
  if (r < 0.25 && l > 0.6) return Gesture.handRight;
  if ((smile ?? 0) > 0.6) return Gesture.openHand;
  return Gesture.none;
}

// ---------------- גוף ----------------

/// נקודות בפיקסלים (y גדל כלפי מטה). מחזיר null חסרים.
Gesture classifyPose({Pt? lWrist, Pt? rWrist, Pt? lShoulder, Pt? rShoulder, bool mirrored = true}) {
  if (lShoulder == null || rShoulder == null || lWrist == null || rWrist == null) return Gesture.none;
  final width = (lShoulder.x - rShoulder.x).abs();
  if (width < 1) return Gesture.none;
  final lUp = lWrist.y < lShoulder.y - width * 0.3;
  final rUp = rWrist.y < rShoulder.y - width * 0.3;
  if (lUp && rUp) return Gesture.openHand;
  final lOut = (lWrist.x - lShoulder.x).abs() > width * 1.1 && (lWrist.y - lShoulder.y).abs() < width * 0.6;
  final rOut = (rWrist.x - rShoulder.x).abs() > width * 1.1 && (rWrist.y - rShoulder.y).abs() < width * 0.6;
  // "שמאל" של האדם; במצלמה קדמית זה גם השמאל שלו על המסך המשוקף
  if (lOut && !rOut) return mirrored ? Gesture.handLeft : Gesture.handRight;
  if (rOut && !lOut) return mirrored ? Gesture.handRight : Gesture.handLeft;
  return Gesture.fist;
}

/// זווית יד מהכתף לשורש כף היד: 0 = למטה, π/2 = לצד, π = למעלה. (y גדל כלפי מטה)
double? armAngle(Pt? shoulder, Pt? wrist) {
  if (shoulder == null || wrist == null) return null;
  final dx = (wrist.x - shoulder.x).abs(), dy = wrist.y - shoulder.y;
  if (dx == 0 && dy == 0) return null;
  return math.atan2(dx, dy);
}

/// הטיית ראש (מעלות, חיובי = לצד ימין של התמונה) → רדיאנים לדמות, מוגבל ל-±0.5.
double headTiltFromRoll(double rollDeg, {bool mirrored = true}) {
  final r = (mirrored ? -rollDeg : rollDeg) * math.pi / 180;
  return r.clamp(-0.5, 0.5).toDouble();
}

/// מזהה קפיצות לפי גובה הירכיים לאורך זמן.
class JumpDetector {
  final double threshold; // יחסית לרוחב הכתפיים
  double? _baseline;
  bool _inAir = false;
  int jumps = 0;
  JumpDetector({this.threshold = 0.35});

  /// מחזיר true ברגע הנחיתה של קפיצה (פעם אחת לכל קפיצה).
  bool update({required double hipY, required double shoulderWidth}) {
    if (shoulderWidth <= 0) return false;
    final base = _baseline ??= hipY;
    final rise = (base - hipY) / shoulderWidth;
    if (!_inAir && rise > threshold) {
      _inAir = true;
      return false;
    }
    if (_inAir && rise < threshold * 0.4) {
      _inAir = false;
      jumps++;
      return true;
    }
    if (!_inAir) _baseline = base * 0.9 + hipY * 0.1; // מתעדכן לאט כשעומדים
    return false;
  }
}

// ---------------- כרטיסים ----------------

/// כרטיס QR של Robokeff → מחווה (רק לכרטיסים "רציפים" כמו קדימה/עצור).
Gesture cardToGesture(String? text) => cardFromQr(text)?.gesture ?? Gesture.none;


/// תנועות גוף נוספות (מעבר לארבעת הסימנים): ידיים פתוחות לצדדים, ידיים שלובות, הרמת רגל.
enum PoseMove { armsOpen, armsCrossed, rightLeg, leftLeg }

const poseMoveNames = {
  PoseMove.armsOpen: 'ידיים פתוחות לצדדים (180°)',
  PoseMove.armsCrossed: 'ידיים שלובות',
  PoseMove.rightLeg: 'הרמת רגל ימין',
  PoseMove.leftLeg: 'הרמת רגל שמאל',
};

const poseMoveEmoji = {PoseMove.armsOpen: '🙆', PoseMove.armsCrossed: '🙅', PoseMove.rightLeg: '🦵', PoseMove.leftLeg: '🦵'};

/// מפתחות: ls/rs כתפיים, lw/rw שורש כף יד, lh/rh ירכיים, lk/rk ברכיים, la/ra קרסוליים (צד של האדם, בפיקסלים).
PoseMove? classifyPoseMove(Map<String, Pt> p) {
  final ls = p['ls'], rs = p['rs'];
  if (ls == null || rs == null) return null;
  final sw = (ls.x - rs.x).abs();
  if (sw < 1) return null;
  final lh = p['lh'], rh = p['rh'];
  final shoulderY = (ls.y + rs.y) / 2;
  final hipY = lh != null && rh != null ? (lh.y + rh.y) / 2 : shoulderY + sw * 1.6;
  final torso = (hipY - shoulderY).abs().clamp(sw * 0.8, sw * 3).toDouble();
  // רגל מורמת: הברך (או הקרסול) גבוהה בהרבה מהשנייה
  final lk = p['lk'], rk = p['rk'], la = p['la'], ra = p['ra'];
  bool raised(Pt? k, Pt? ok, Pt? a, Pt? oa) =>
      (k != null && ok != null && k.y < ok.y - torso * 0.28) || (a != null && oa != null && a.y < oa.y - torso * 0.4);
  final rUp = raised(rk, lk, ra, la), lUp = raised(lk, rk, la, ra);
  if (rUp && !lUp) return PoseMove.rightLeg;
  if (lUp && !rUp) return PoseMove.leftLeg;
  final lw = p['lw'], rw = p['rw'];
  if (lw == null || rw == null) return null;
  // ידיים פתוחות: שתי הידיים בגובה הכתפיים ורחוקות זו מזו (קו ישר)
  final level = (lw.y - ls.y).abs() < torso * 0.35 && (rw.y - rs.y).abs() < torso * 0.35;
  if (level && (lw.x - rw.x).abs() > sw * 2.6) return PoseMove.armsOpen;
  // ידיים שלובות: הידיים מול החזה וכל יד עברה לצד השני
  final chest = lw.y > shoulderY - torso * 0.15 && lw.y < hipY && rw.y > shoulderY - torso * 0.15 && rw.y < hipY;
  final crossed = (lw.x - rw.x).sign != (ls.x - rs.x).sign && (lw.x - rw.x).abs() > sw * 0.1;
  if (chest && crossed) return PoseMove.armsCrossed;
  return null;
}


/// צבעים נוספים לזיהוי (מעבר לארבעת הצבעים הבסיסיים). מה הם עושים — בכללים שלי.
enum ExtraColor { orange, purple, pink, cyan, white, black }

const extraColorNames = {
  ExtraColor.orange: 'כתום',
  ExtraColor.purple: 'סגול',
  ExtraColor.pink: 'ורוד',
  ExtraColor.cyan: 'תכלת',
  ExtraColor.white: 'לבן',
  ExtraColor.black: 'שחור',
};

const extraColorArgb = {
  ExtraColor.orange: 0xFFFF8A00,
  ExtraColor.purple: 0xFF8B5CF6,
  ExtraColor.pink: 0xFFFF5FA2,
  ExtraColor.cyan: 0xFF22D3EE,
  ExtraColor.white: 0xFFFFFFFF,
  ExtraColor.black: 0xFF111111,
};

ExtraColor? classifyExtraColor(int r, int g, int b) {
  final (h, s, v) = rgbToHsv(r, g, b);
  if (v < 0.13) return ExtraColor.black;
  if (s < 0.12 && v > 0.82) return ExtraColor.white;
  if (s < 0.35 || v < 0.2) return null;
  if (h >= 18 && h < 40) return ExtraColor.orange;
  if (h >= 165 && h < 190) return ExtraColor.cyan;
  if (h >= 255 && h < 290) return ExtraColor.purple;
  if (h >= 290 && h < 335) return ExtraColor.pink;
  return null;
}
