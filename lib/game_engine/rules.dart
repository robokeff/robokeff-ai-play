import 'dart:convert';

import '../gesture_rules/gesture.dart';
import 'actions.dart';

/// הכללים של ילד: "כשאני מראה X — הרובוט עושה Y".
/// רמה 1: פעולה אחת לכל סימן. רמה 2: רצף של עד [maxSteps] פעולות.
class RuleSet {
  static const maxSteps = 6;
  static const signs = [Gesture.openHand, Gesture.fist, Gesture.handLeft, Gesture.handRight];

  int level;
  final Map<Gesture, List<RobotAction>> rules;
  RuleSet({this.level = 1, Map<Gesture, List<RobotAction>>? rules}) : rules = rules ?? defaults();

  static Map<Gesture, List<RobotAction>> defaults() => {
        Gesture.openHand: [RobotAction.forward],
        Gesture.fist: [RobotAction.stop],
        Gesture.handLeft: [RobotAction.left],
        Gesture.handRight: [RobotAction.right],
      };

  List<RobotAction> actionsFor(Gesture g) => rules[g] ?? const [];

  /// ברמה 1 תמיד פעולה אחת; ברמה 2 הרצף כולו.
  List<RobotAction> effective(Gesture g) {
    final a = actionsFor(g);
    if (a.isEmpty) return a;
    return level == 1 ? [a.first] : a;
  }

  /// פעולת תנועה אחת = מתמשכת (כל עוד מראים). אחרת = תוכנית שרצה פעם אחת.
  bool isContinuous(Gesture g) {
    final a = effective(g);
    return a.length == 1 && motionActions.contains(a.first);
  }

  /// מיפוי למנוע המחוות — רק לסימנים המתמשכים.
  GestureMapping toMapping() => GestureMapping({
        for (final g in signs)
          if (isContinuous(g)) g: motionCommand(effective(g).first)!,
      });

  void set(Gesture g, List<RobotAction> actions) {
    rules[g] = actions.take(maxSteps).toList();
  }

  Map<String, dynamic> toJson() => {
        'level': level,
        'rules': {for (final e in rules.entries) e.key.name: e.value.map((a) => a.name).toList()},
      };

  static RuleSet fromJson(Map<String, dynamic> j) {
    final r = defaults();
    final raw = j['rules'] as Map<String, dynamic>? ?? {};
    for (final e in raw.entries) {
      final g = Gesture.values.where((x) => x.name == e.key).firstOrNull;
      if (g == null || g == Gesture.none) continue;
      r[g] = (e.value as List).map((n) => RobotAction.values.where((a) => a.name == n).firstOrNull).whereType<RobotAction>().take(maxSteps).toList();
    }
    return RuleSet(level: (j['level'] as int? ?? 1).clamp(1, 2), rules: r);
  }

  String encode() => jsonEncode(toJson());
  static RuleSet decode(String? s) {
    if (s == null) return RuleSet();
    try {
      return fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return RuleSet();
    }
  }
}

/// שמות הסימנים לפי מצב המצלמה, כדי שהילד יבין מה הוא מראה.
String signName(Gesture g, String mode) {
  const names = {
    'hand': ['יד פתוחה', 'אגרוף', 'יד שמאלה', 'יד ימינה'],
    'face': ['ראש ישר', 'מבט למטה', 'הטיית ראש שמאלה', 'הטיית ראש ימינה'],
    'expressions': ['חיוך', 'עיניים עצומות', 'קריצה שמאל', 'קריצה ימין'],
    'pose': ['ידיים למעלה', 'ידיים למטה', 'יד שמאל לצד', 'יד ימין לצד'],
    'color': ['ירוק', 'אדום', 'כחול', 'צהוב'],
    'ball': ['כדור באמצע', 'כדור קרוב', 'כדור משמאל', 'כדור מימין'],
  };
  final list = names[mode] ?? names['hand']!;
  return switch (g) {
    Gesture.openHand => list[0],
    Gesture.fist => list[1],
    Gesture.handLeft => list[2],
    Gesture.handRight => list[3],
    Gesture.none => '',
  };
}
