import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';

/// בונה יד מלאכותית: [extended] אצבעות פרושות, מרכז כף היד ב-[cx].
List<Pt> hand({int extended = 4, double cx = 0.5}) {
  final lm = List<Pt>.filled(21, Pt(cx, 0.8));
  lm[0] = Pt(cx, 0.8); // שורש כף היד
  lm[9] = Pt(cx, 0.6);
  const tips = [8, 12, 16, 20], pips = [6, 10, 14, 18];
  for (var i = 0; i < 4; i++) {
    lm[pips[i]] = Pt(cx, 0.55);
    lm[tips[i]] = i < extended ? Pt(cx, 0.35) : Pt(cx, 0.65); // מקופלת = קרובה לשורש
  }
  return lm;
}

void main() {
  const c = HandClassifier(mirrored: false);

  test('יד פתוחה במרכז = קדימה', () => expect(c.classify(hand()), Gesture.openHand));
  test('אגרוף = עצור', () => expect(c.classify(hand(extended: 0)), Gesture.fist));
  test('אצבע אחת עדיין אגרוף', () => expect(c.classify(hand(extended: 1)), Gesture.fist));
  test('מצב ביניים לא מזיז', () => expect(c.classify(hand(extended: 2)), Gesture.none));
  test('יד בצד ימין', () => expect(c.classify(hand(cx: 0.85)), Gesture.handRight));
  test('יד בצד שמאל', () => expect(c.classify(hand(cx: 0.15)), Gesture.handLeft));
  test('מצלמה קדמית הופכת צדדים', () {
    expect(const HandClassifier(mirrored: true).classify(hand(cx: 0.85)), Gesture.handLeft);
  });
  test('אין יד', () {
    expect(c.classify(null), Gesture.none);
    expect(c.classify([]), Gesture.none);
  });

  test('מיפוי ברירת מחדל', () {
    const m = GestureMapping.standard;
    expect(m.commandFor(Gesture.openHand), RobotCommand.forward);
    expect(m.commandFor(Gesture.fist), RobotCommand.stop);
    expect(m.commandFor(Gesture.handLeft), RobotCommand.turnLeft);
    expect(m.commandFor(Gesture.handRight), RobotCommand.turnRight);
    expect(m.commandFor(Gesture.none), isNull);
  });

  test('אפשר לשנות מיפוי', () {
    final m = GestureMapping.standard.withChange(Gesture.openHand, RobotCommand.turnLeft);
    expect(m.commandFor(Gesture.openHand), RobotCommand.turnLeft);
    expect(GestureMapping.standard.commandFor(Gesture.openHand), RobotCommand.forward);
  });
}
