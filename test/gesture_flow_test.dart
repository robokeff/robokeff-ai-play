import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/game_engine/rules.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';

import 'support/rig.dart';

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  group('פנייה בסימן', () {
    testWidgets('מורידים את היד מיד — הרובוט בכל זאת משלים 90°', (t) async {
      final rig = Rig(t);
      await rig.open(CameraMode.hand);
      rig.bot.turnMs = 1200;
      await rig.show(handFrame(.85), 8);
      await rig.show(none, 24);
      final i = rig.bot.log.indexOf('turn left 90');
      expect(rig.bot.log[i + 1], 'done', reason: '${rig.bot.log}'); // לא 'interrupted'
      await rig.close();
    });

    testWidgets('מחזיקים את היד — פנייה אחת בלבד; מורידים ומראים שוב — עוד אחת', (t) async {
      final rig = Rig(t);
      await rig.open(CameraMode.hand);
      await rig.show(handFrame(.85), 40);
      expect(rig.moves.where((x) => x == 'turn left 90').length, 1);
      await rig.show(none, 8);
      await rig.show(handFrame(.85), 14);
      expect(rig.moves.where((x) => x == 'turn left 90').length, 2);
      await rig.close();
    });

    testWidgets('אגרוף באמצע פנייה עוצר אותה', (t) async {
      final rig = Rig(t);
      await rig.open(CameraMode.hand);
      rig.bot.turnMs = 8000;
      await rig.show(handFrame(.85), 30);
      expect(rig.bot.log.last, 'turn left 90');
      await rig.show(handFrame(.85, open: false), 10);
      expect(rig.bot.log.skipWhile((x) => x != 'turn left 90').take(3), ['turn left 90', 'interrupted', 'stop']);
      await rig.close();
    });

    testWidgets('גוף: הורדת הידיים אחרי הסימן לא קוטעת; ידיים שלובות כן', (t) async {
      final rig = Rig(t);
      await rig.open(CameraMode.pose);
      rig.bot.turnMs = 1500;
      await rig.show(pose(lw: const Pt(500, 205)), 10);
      await rig.show(pose(), 26);
      var i = rig.bot.log.indexOf('turn left 90');
      expect(rig.bot.log[i + 1], 'done', reason: '${rig.bot.log}');
      await rig.close();
      await rig.open(CameraMode.pose);
      rig.bot.turnMs = 8000;
      await rig.show(pose(lw: const Pt(500, 205)), 30);
      await rig.show(pose(lw: const Pt(270, 280), rw: const Pt(330, 285)), 10);
      i = rig.bot.log.indexOf('turn left 90');
      expect(rig.bot.log.sublist(i, i + 3), ['turn left 90', 'interrupted', 'stop']);
      await rig.close();
    });

    testWidgets('נסיעה ואז סימן עם רצף מהכללים: העצירה של הנסיעה לא קוטעת את הרצף', (t) async {
      final rig = Rig(t);
      await rig.open(CameraMode.hand, rules: RuleSet(level: 2)..set(Gesture.handLeft, [RobotAction.left, RobotAction.forward]));
      rig.bot.turnMs = 1500;
      await rig.show(handFrame(.5), 10);
      await rig.showUntil(handFrame(.85), () => rig.after('turn left 90', 3).length == 3);
      expect(rig.after('turn left 90', 3), ['turn left 90', 'drive forward', 'done'], reason: '${rig.bot.log}');
      await rig.close();
    });

    testWidgets('קדימה בלי הגבלה: אגרוף עוצר גם אם הרובוט עמד קודם', (t) async {
      final rig = Rig(t);
      await rig.open(CameraMode.hand, rules: RuleSet(level: 1)..set(Gesture.openHand, [RobotAction.forwardNonStop]));
      await rig.show(handFrame(.5, open: false), 3); // אגרוף: כבר במצב "עצור"
      await rig.show(handFrame(.5), 12);
      expect(rig.moves.last, 'drive forward');
      await rig.show(handFrame(.5, open: false), 6);
      expect(rig.moves.last, 'stop');
      await rig.show(none, 10);
      expect(rig.moves.last, 'stop');
      await rig.close();
    });
  });

  test('אגרוף עם אגודל מהצד = עצור, לא "אגודל למעלה"', () {
    final p = hand(.5, open: false);
    p[2] = const Pt(.42, .74);
    p[3] = const Pt(.36, .70);
    p[4] = const Pt(.28, .68); // האגודל פרוש הצידה, לא מעל פרקי האצבעות
    expect(classifyFingers(p), isNull);
    expect(const HandClassifier().classify(p), Gesture.fist);
    p[4] = const Pt(.36, .45); // למעלה
    expect(classifyFingers(p), FingerSign.thumb);
  });

  test('הטיית ראש לפי העיניים', () {
    // מצלמה קדמית לא משוקפת: הראש נוטה לשמאל של הילד = לימין התמונה = העין הימנית בתמונה נמוכה יותר
    final lean = leanFromEyes(const Pt(200, 120), const Pt(100, 80))!;
    expect(lean, closeTo(math.atan2(40, 100) * 180 / math.pi, 1e-9));
    expect(classifyFace(roll: lean, pitch: 0), Gesture.handLeft);
    expect(classifyFace(roll: leanFromEyes(const Pt(200, 80), const Pt(100, 120))!, pitch: 0), Gesture.handRight);
    expect(leanFromEyes(null, const Pt(1, 1)), isNull);
  });
}
