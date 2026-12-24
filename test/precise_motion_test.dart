import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/blocks.dart';
import 'package:robokeff_ai_play/blocks/python.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';
import 'package:robokeff_ai_play/voice/voice_commands.dart';

void main() {
  test('חישוב פנייה ומרחק לפי מידות הרובוט', () {
    final c = M5MotorConfig(wheelCm: 6, trackCm: 12, turnCal: 1);
    expect(c.turnMotorDegrees(90), 180); // 90 × 12 ÷ 6
    expect(c.turnMotorDegrees(-45), 90);
    expect(c.distanceMotorDegrees(30), closeTo(572.96, 0.01)); // 30 ÷ (π·6) × 360
    expect(M5MotorConfig.fromJson(c.toJson()).trackCm, 12);
  });

  test('כיוון המנועים בפנייה ובנסיעה ישרה (M5 מנוגד)', () {
    final c = M5MotorConfig(speed: 40, wheelCm: 6, trackCm: 12);
    expect(M5Motion.driveCmCall(c, 30), startsWith('_rk_sync(1, -1, 40, 0, 573.0)'));
    expect(M5Motion.driveCmCall(c, -20), startsWith('_rk_sync(-1, 1,'));
    expect(M5Motion.turnCall(c, 90), '_rk_turn(1, 1, 50, 180.0, 6.0, 1.91)'); // מהירות הפנייה + תיקון תנופה // ימינה: שני המנועים באותו סימן (מנוגד פיזית)
    expect(M5Motion.turnCall(c, -90), '_rk_turn(-1, -1, 50, 180.0, 6.0, 1.91)');
    expect(M5Motion.turnCall(M5MotorConfig()..turnPower = 90, 90), startsWith('_rk_turn(1, 1, 90,')); // מהירות הפנייה מההגדרות
    expect(M5Motion.driveSecondsCall(c, 2), '_rk_sync(1, -1, 40, 100, 0)');
  });

  test('בלוקים מדויקים נכנסים לקוד עם פונקציות המקודדים', () {
    final code = BlockPython(M5MotorConfig()).compile([
      Block(BlockType.turnDeg, motor: RobotCommand.turnLeft, value: 90),
      Block(BlockType.driveCm, motor: RobotCommand.forward, value: 30),
      Block(BlockType.action, action: RobotAction.right45),
    ]);
    expect(code, contains('def _rk_turn('));
    expect(code, contains('def _rk_sync('));
    expect(code, contains('GetMotorCode'));
    expect(BlockPython(M5MotorConfig()).compile([Block(BlockType.beep)]), isNot(contains('def _rk_turn(')));
    final b = Block.fromJson(Block(BlockType.turnDeg, motor: RobotCommand.turnRight, value: 45).toJson());
    expect((b.type, b.motor, b.value), (BlockType.turnDeg, RobotCommand.turnRight, 45.0));
  });

  test('קול: "ימינה 90" ו"שמאלה 45 מעלות"', () {
    expect(VoiceParser.parse('ימינה 90', VoiceSettings())!.action, RobotAction.right90);
    expect(VoiceParser.parse('תפנה שמאלה 45 מעלות', VoiceSettings())!.action, RobotAction.left45);
    expect(VoiceParser.parse('נסיעה ישרה', VoiceSettings())!.action, RobotAction.straightSync);
    expect(VoiceParser.parse('ימינה', VoiceSettings())!.action, RobotAction.right);
  });

  test('מנוע בודד לפי מעלות (BE-3581) ושליחת רק מה שצריך', () {
    final c = M5MotorConfig(speed: 40);
    expect(M5Motion.motorDegCall(c, 2, -360), '_rk_mdeg(2, -40, 360.0)');
    final prog = M5Motion.program(M5Motion.turnCall(c, 90));
    expect(prog, contains('def _rk_turn('));
    expect(prog, isNot(contains('def _rk_sync(')));
    expect(prog, isNot(contains('def _rk_mdeg(')));
    expect(prog.length, lessThan(1900)); // העלאה מהירה
    expect(M5Motion.turnShort(M5Motion.turnCall(c, 90)).length, lessThan(160)); // מהפנייה השנייה — כמעט מיד
    final b = Block.fromJson(Block(BlockType.motorDeg, times: 2, value: -90).toJson());
    expect((b.times, b.value), (2, -90.0));
    expect(BlockPython(c).compile([b]), contains('_rk_mdeg(2, -40, 90.0)'));
  });

  test('רצף פעולות (קול/כללים) נשלח לבקר כתוכנית אחת עם המתנות', () {
    final code = BlockPython(M5MotorConfig(speed: 50)).compile([
      Block(BlockType.action, action: RobotAction.forward),
      Block(BlockType.action, action: RobotAction.right90),
      Block(BlockType.action, action: RobotAction.beep),
    ]);
    expect(code, contains('_rk_motors(50, -50)'));
    expect(code, contains('_rk_wait(0.90)'));
    expect(code, contains('_rk_turn('));
    expect(code, contains('rcu.SetInSound(1047, 200)'));
    expect(code.trim().endsWith('_rk_stop()'), isTrue);
  });

  test('לומדים את התנופה בפנייה', () {
    final c = M5MotorConfig();
    expect(c.learnTurn(200, 180), isTrue); // הסתובב 20° יותר מדי
    expect(c.turnLead, greaterThan(6));
    expect(c.learnTurn(10, 180), isFalse); // מדידה חריגה — מתעלמים
  });
}
