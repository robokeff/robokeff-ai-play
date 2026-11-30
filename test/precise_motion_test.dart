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
    expect(M5Motion.turnCall(c, 90), '_rk_turn(1, 1, 55, 180.0)'); // ימינה: שני המנועים באותו סימן (מנוגד פיזית)
    expect(M5Motion.turnCall(c, -90), '_rk_turn(-1, -1, 55, 180.0)');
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
}
