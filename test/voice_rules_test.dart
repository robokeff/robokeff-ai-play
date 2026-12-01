import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/blocks.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/game_engine/rules.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';
import 'package:robokeff_ai_play/voice/voice_commands.dart';

void main() {
  final s = VoiceSettings();
  VoiceCommand? p(String t, [VoiceSettings? x]) => VoiceParser.parse(t, x ?? s);

  test('פקודות קוליות בסיסיות', () {
    expect(p('קדימה')!.action, RobotAction.forward);
    expect(p('תסע אחורה')!.action, RobotAction.backward);
    expect(p('ימינה')!.action, RobotAction.right);
    expect(p('תסתובב שמאלה')!.action, RobotAction.left);
    expect(p('רקוד')!.action, RobotAction.dance);
    expect(p('go forward')!.action, RobotAction.forward);
    expect(p('בלה בלה'), isNull);
  });

  test('עצור תמיד קודם', () {
    expect(p('קדימה עצור')!.kind, VoiceKind.stop);
    expect(p('די')!.kind, VoiceKind.stop);
    final w = VoiceSettings(wakeWord: true);
    expect(p('עצור', w)!.kind, VoiceKind.stop); // גם בלי מילת הפעלה
    expect(p('קדימה', w), isNull);
    expect(p('רובוט קדימה', w)!.action, RobotAction.forward);
  });

  test('מספר פעמים, נורה, מנגינה וטקסט', () {
    expect(p('קדימה 3 פעמים')!.times, 3);
    expect(p('ימינה פעמיים')!.times, 2);
    expect(p('קדימה 3 פעמים', VoiceSettings(numbers: false))!.times, 1);
    expect(p('אור אדום')!.led, 1);
    expect(p('תכלת')!.led, 6);
    expect(p('סגול')!.led, 5);
    expect(p('כבה את האור')!.led, 0);
    expect(p('נגן מנגינה')!.kind, VoiceKind.melody);
    final t = p('כתוב שלום חברים')!;
    expect(t.kind, VoiceKind.text);
    expect(t.text, 'שלום חברים');
  });

  test('מילים משלכם', () {
    final x = VoiceSettings(extra: {'forward': ['טוס']});
    expect(p('טוס', x)!.action, RobotAction.forward);
    final back = VoiceSettings.decode(x.encode());
    expect(back.extra['forward'], ['טוס']);
  });

  test('תכלת = 6 וסגול = 5 (נבדק ברובוט)', () {
    expect(M5Repl.ledPalette.firstWhere((c) => c.name == 'תכלת').code, 6);
    expect(M5Repl.ledPalette.firstWhere((c) => c.name == 'סגול').code, 5);
    expect(ledNames[6], 'תכלת');
  });

  test('ג\'ויסטיק: מהירות יחסית', () {
    final c = M5MotorConfig(speed: 100, invertRight: false);
    expect(c.toPortsRaw(0.5, 0.5), (50, 50));
    expect(c.toPortsRaw(1, -1), (50, -50)); // פנייה במקום — מהירות הפנייה מההגדרות
    expect(c.toPortsRaw(0.1, 0), (20, 0)); // מינימום
  });

  test('כלל עם תוכנית מתקדמת נשמר ומחליף פעולות', () {
    final r = RuleSet(level: 2);
    r.setProgram(Gesture.openHand, [
      Block(BlockType.repeat, times: 2, body: [Block(BlockType.led, led: 1), Block(BlockType.beep)]),
      Block(BlockType.text, text: 'שלום'),
    ]);
    expect(r.isContinuous(Gesture.openHand), isFalse);
    final back = RuleSet.decode(r.encode());
    expect(back.programFor(Gesture.openHand)!.length, 2);
    expect(back.programFor(Gesture.fist), isNull);
    final quiet = withoutSound(back.programFor(Gesture.openHand)!);
    expect(quiet.first.body.length, 1); // הצפצוף הוסר
  });

  test('פקודה קולית משלכם עם רצף פעולות', () {
    final x = VoiceSettings(custom: [CustomVoiceCommand('מסיבה', [RobotAction.dance, RobotAction.spin, RobotAction.beep])]);
    final c = VoiceParser.parse('בוא נעשה מסיבה', x)!;
    expect(c.kind, VoiceKind.sequence);
    expect(c.actions.length, 3);
    final back = VoiceSettings.decode(x.encode());
    expect(back.custom.single.phrase, 'מסיבה');
    expect(VoiceParser.parse('עצור מסיבה', x)!.kind, VoiceKind.stop); // עצירה תמיד קודמת
  });
}
