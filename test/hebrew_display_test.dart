import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/media/hebrew_display.dart';
import 'package:robokeff_ai_play/vision/cards.dart';

void main() {
  test('עברית: אותיות ובדיקה', () {
    expect(HebrewDisplay.hasHebrew('שלום'), isTrue);
    expect(HebrewDisplay.hasHebrew('Hello'), isFalse);
    expect(HebrewDisplay.validate('שלום'), isNull);
    expect(HebrewDisplay.letters('שלום').length, 4);
    expect(HebrewDisplay.scroll('שלום'), isNotEmpty);
    expect(HebrewDisplay.validate('א' * 60), isNotNull);
  });

  test('אנגלית נשלחת כטקסט רגיל', () {
    final l = HebrewDisplay.autoLines('Hi!');
    expect(l.join('\n'), contains('SetDisplayStr("Hi!")'));
    final h = HebrewDisplay.autoLines('שלום');
    expect(h.join('\n'), contains('SetDisplayPatternTime'));
  });

  test('כרטיס אחורה ופקודת אחורה', () {
    final c = robotCards.firstWhere((c) => c.code == 'BACKWARD');
    expect(c.name, 'אחורה');
    expect(actionFromCommand(RobotCommand.backward), RobotAction.backward);
    expect(motionCommand(RobotAction.backward), RobotCommand.backward);
  });
}
