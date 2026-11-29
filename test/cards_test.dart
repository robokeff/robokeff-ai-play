import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/vision/cards.dart';

void main() {
  test('לכל כרטיס קוד ייחודי', () {
    final codes = robotCards.map((c) => c.code).toList();
    expect(codes.toSet().length, codes.length);
  });

  test('יש כרטיסים מכל הסוגים', () {
    for (final cat in CardCategory.values) {
      expect(robotCards.where((c) => c.category == cat), isNotEmpty, reason: cardCategoryNames[cat]);
    }
  });

  test('כל תוכנית קצרה מ-7 שניות ובלי צעדים ארוכים מ-3 שניות (בטיחות)', () {
    for (final c in robotCards.where((c) => c.isProgram)) {
      expect(c.steps, isNotEmpty, reason: c.code);
      expect(programMs(c), lessThanOrEqualTo(7000), reason: c.code);
      for (final s in c.steps) {
        expect(s.ms, lessThanOrEqualTo(3000), reason: c.code);
        expect(s.speed, inInclusiveRange(0, 1), reason: c.code);
      }
    }
  });

  test('קריאת QR', () {
    expect(cardFromQr('ROBOKEFF:SIGN_STOP')!.gesture, Gesture.fist);
    expect(cardFromQr('robokeff:num_3')!.steps.where((s) => s.cmd == RobotCommand.forward).length, 3);
    expect(cardFromQr('ROBOKEFF:SHAPE_SQUARE')!.steps.length, 8);
    expect(cardFromQr('ROBOKEFF:ANIMAL_TURTLE')!.steps.single.speed, lessThan(0.5));
    expect(cardFromQr('ROBOKEFF:NOPE'), isNull);
    expect(cardFromQr('hello'), isNull);
  });
}
