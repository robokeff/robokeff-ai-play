import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/game_engine/rules.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/robot_transport/humanoid.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';

void main() {
  group('דמות אדם', () {
    test('הולכת ימינה ושמאלה', () {
      final h = Humanoid();
      final t = DateTime.now();
      h.walk(1, max: const Duration(seconds: 5));
      h.step(const Duration(milliseconds: 500), now: t);
      expect(h.x, greaterThan(0.5));
      h.walk(-1, max: const Duration(seconds: 5));
      h.step(const Duration(milliseconds: 1000), now: t);
      expect(h.x, lessThan(0.5));
    });

    test('בקצה מסתובבת וחוזרת פנימה — לא נתקעת', () {
      final h = Humanoid();
      final t = DateTime.now();
      h.walk(1, max: const Duration(seconds: 60));
      var edges = 0;
      for (var i = 0; i < 400; i++) {
        if (h.step(const Duration(milliseconds: 50), now: t) == 'edge') edges++;
        expect(h.x, inInclusiveRange(Humanoid.minX, Humanoid.maxX));
      }
      expect(edges, greaterThanOrEqualTo(2));
      expect(h.walking, isTrue);
    });

    test('הליכה מוגבלת בזמן', () {
      final h = Humanoid();
      final t = DateTime.now();
      h.walk(1, max: const Duration(milliseconds: 100));
      h.step(const Duration(milliseconds: 16), now: t.add(const Duration(seconds: 1)));
      expect(h.walking, isFalse);
    });

    test('ידיים למעלה, נפנוף וקפיצה', () {
      final h = Humanoid();
      h.play(RobotAction.armsUp);
      h.step(const Duration(milliseconds: 100));
      expect(h.armL, greaterThan(2.5));
      expect(h.armR, greaterThan(2.5));
      h.reset();
      h.play(RobotAction.jump);
      h.step(const Duration(milliseconds: 400));
      expect(h.jumpY, greaterThan(0.5));
      h.step(const Duration(milliseconds: 600));
      expect(h.busy, isFalse);
      expect(h.jumpY, closeTo(0, 1e-9));
    });

    test('מחקה את הידיים של הילד', () {
      final h = Humanoid()
        ..mimicL = 3.0
        ..mimicR = 0.1;
      h.step(const Duration(milliseconds: 16));
      expect(h.armL, 3.0);
      expect(h.armR, 0.1);
    });
  });

  group('כללים', () {
    test('ברירת מחדל = תנועה רגילה, הכול מתמשך', () {
      final r = RuleSet();
      for (final g in RuleSet.signs) {
        expect(r.isContinuous(g), isTrue);
      }
      expect(r.toMapping().commandFor(Gesture.openHand), RobotCommand.forward);
    });

    test('רמה 1: פעולה אחת בלבד', () {
      final r = RuleSet(level: 1)..set(Gesture.openHand, [RobotAction.wave, RobotAction.jump]);
      expect(r.effective(Gesture.openHand), [RobotAction.wave]);
      expect(r.isContinuous(Gesture.openHand), isFalse);
      expect(r.toMapping().commandFor(Gesture.openHand), isNull);
    });

    test('רמה 2: רצף, עד 6 פעולות', () {
      final r = RuleSet(level: 2)..set(Gesture.fist, List.filled(10, RobotAction.spin));
      expect(r.effective(Gesture.fist).length, RuleSet.maxSteps);
      r.set(Gesture.fist, [RobotAction.wave, RobotAction.spin, RobotAction.jump]);
      expect(r.effective(Gesture.fist), [RobotAction.wave, RobotAction.spin, RobotAction.jump]);
    });

    test('נשמר ונטען', () {
      final r = RuleSet(level: 2)..set(Gesture.handLeft, [RobotAction.dance, RobotAction.beep]);
      final back = RuleSet.decode(r.encode());
      expect(back.level, 2);
      expect(back.actionsFor(Gesture.handLeft), [RobotAction.dance, RobotAction.beep]);
      expect(RuleSet.decode('not json').level, 1);
      expect(RuleSet.decode(null).actionsFor(Gesture.fist), [RobotAction.stop]);
    });

    test('כל פעולה קצרה ובטוחה לרובוט', () {
      for (final a in RobotAction.values) {
        final info = actionInfo[a]!;
        expect(info.ms, inInclusiveRange(200, 2500), reason: a.name);
        final total = info.carSteps.fold<int>(0, (s, x) => s + x.ms);
        expect(total, lessThanOrEqualTo(2500), reason: a.name);
      }
    });

    test('שמות סימנים לכל מצב', () {
      expect(signName(Gesture.openHand, 'color'), 'ירוק');
      expect(signName(Gesture.fist, 'hand'), 'אגרוף');
      expect(signName(Gesture.handRight, 'unknown'), 'יד ימינה');
    });
  });

  group('זוויות למחקה', () {
    test('יד למטה, לצד ולמעלה', () {
      const s = Pt(100, 100);
      expect(armAngle(s, const Pt(100, 200)), closeTo(0, 0.01));
      expect(armAngle(s, const Pt(200, 100)), closeTo(math.pi / 2, 0.01));
      expect(armAngle(s, const Pt(100, 0)), closeTo(math.pi, 0.01));
      expect(armAngle(null, s), isNull);
    });
    test('הטיית ראש מוגבלת', () {
      expect(headTiltFromRoll(90, mirrored: false), 0.5);
      expect(headTiltFromRoll(10, mirrored: true), lessThan(0));
    });
  });
}
