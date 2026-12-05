import 'dart:convert';
import 'dart:math' as math;

import '../gesture_rules/gesture.dart';
import 'cards.dart';

/// "מי זה?" — זיהוי פנים של אנשים שהרובוט למד, לפי יחסי מרחקים בפנים:
/// המרחק בין העיניים הוא קנה המידה, ומולו: עיניים→אף, עיניים→פה, רוחב הפה, עובי השפה, רוחב הפנים.
/// היחסים לא תלויים בגודל/מרחק מהמצלמה. זה זיהוי חינוכי (לא אבטחה) — נשמר רק במכשיר.
class FaceProfile {
  final String id;
  String name;
  List<double> vec;
  FaceProfile(this.id, this.name, this.vec);

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'vec': vec};
  static FaceProfile fromJson(Map<String, dynamic> j) =>
      FaceProfile('${j['id']}', '${j['name']}', [for (final v in j['vec'] as List) (v as num).toDouble()]);

  /// "כרטיס" של הפנים — כמו כרטיס QR: אפשר לקבוע לו פעולות/תוכנית (ברירת מחדל: נענוע שלום + צפצוף).
  RobotCard get card => RobotCard('face:$id', CardCategory.character, name, 'נענוע שלום',
      steps: const [CardStep(RobotCommand.turnLeft, 250), CardStep(RobotCommand.turnRight, 500), CardStep(RobotCommand.turnLeft, 250)],
      beep: true);
}

String encodeFaces(List<FaceProfile> f) => jsonEncode([for (final p in f) p.toJson()]);
List<FaceProfile> decodeFaces(String? s) {
  if (s == null) return [];
  try {
    return [for (final j in jsonDecode(s) as List) FaceProfile.fromJson(j as Map<String, dynamic>)];
  } catch (_) {
    return [];
  }
}

/// שמות הנקודות: le/re עיניים, nose אף, ml/mr זוויות הפה, mb תחתית השפה, lc/rc צדי הפנים.
/// הנקודות באותן יחידות בשני הצירים (פיקסלים בתמונה הישרה).
List<double>? faceVector(Map<String, Pt> p) {
  final le = p['le'], re = p['re'], nose = p['nose'], ml = p['ml'], mr = p['mr'];
  if (le == null || re == null || nose == null || ml == null || mr == null) return null;
  double dist(Pt a, Pt b) => math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
  final d = dist(le, re);
  if (d < 1e-6) return null;
  final eyes = Pt((le.x + re.x) / 2, (le.y + re.y) / 2);
  final mouth = Pt((ml.x + mr.x) / 2, (ml.y + mr.y) / 2);
  final mb = p['mb'], lc = p['lc'], rc = p['rc'];
  return [
    dist(eyes, nose) / d, // אורך האף
    dist(eyes, mouth) / d, // עיניים → פה
    dist(ml, mr) / d, // רוחב הפה
    dist(nose, mouth) / d, // אף → פה
    mb != null ? dist(mouth, mb) / d : -1, // שפה תחתונה
    lc != null && rc != null ? dist(lc, rc) / d : -1, // רוחב הפנים
  ];
}

/// הפרש יחסי ממוצע בין שני וקטורים (0 = זהים). רכיב חסר (-1) לא נספר.
double faceDistance(List<double> a, List<double> b) {
  var sum = 0.0, n = 0;
  for (var i = 0; i < math.min(a.length, b.length); i++) {
    if (a[i] < 0 || b[i] < 0) continue;
    sum += (a[i] - b[i]).abs() / math.max(b[i], 0.2);
    n++;
  }
  return n == 0 ? 1 : sum / n;
}

/// ממוצע של כמה דגימות (הרשמה) — חציון לכל רכיב, עמיד לרעש.
List<double> averageVector(List<List<double>> samples) {
  final n = samples.first.length;
  return [
    for (var i = 0; i < n; i++)
      () {
        final v = [for (final s in samples) if (s[i] >= 0) s[i]]..sort();
        return v.isEmpty ? -1.0 : v[v.length ~/ 2];
      }(),
  ];
}

/// מי הכי דומה? מחזיר null אם אף אחד לא קרוב מספיק, או ששניים קרובים מדי (לא בטוחים).
(FaceProfile, double)? matchFace(List<double> v, List<FaceProfile> people, {double maxDist = 0.085}) {
  if (people.isEmpty) return null;
  final scored = [for (final p in people) (p, faceDistance(v, p.vec))]..sort((a, b) => a.$2.compareTo(b.$2));
  final best = scored.first;
  if (best.$2 > maxDist) return null;
  if (scored.length > 1 && scored[1].$2 - best.$2 < 0.012) return null;
  return best;
}
