import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/blocks.dart';
import 'package:robokeff_ai_play/blocks/python.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';
import 'package:robokeff_ai_play/share/whatsapp_share.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';
import 'package:robokeff_ai_play/voice/voice_commands.dart';

void main() {
  test('צבעים נוספים', () {
    expect(classifyExtraColor(255, 140, 0), ExtraColor.orange);
    expect(classifyExtraColor(140, 60, 230), ExtraColor.purple);
    expect(classifyExtraColor(255, 80, 170), ExtraColor.pink);
    expect(classifyExtraColor(30, 210, 230), ExtraColor.cyan);
    expect(classifyExtraColor(245, 245, 245), ExtraColor.white);
    expect(classifyExtraColor(10, 10, 12), ExtraColor.black);
    expect(classifyExtraColor(30, 200, 40), isNull); // ירוק = צבע בסיסי
    expect(classifyColor(30, 200, 40), CardColor.green);
  });

  test('נסיעה בלי הגבלה', () {
    expect(nonStopActions[RobotAction.forwardNonStop], isNotNull);
    expect(VoiceParser.parse('קדימה בלי הפסקה', VoiceSettings())!.action, RobotAction.forwardNonStop);
    expect(VoiceParser.parse('סע אחורה כל הזמן', VoiceSettings())!.action, RobotAction.backwardNonStop);
    expect(VoiceParser.parse('קדימה', VoiceSettings())!.action, RobotAction.forward);
    // בבקר: המנועים נדלקים בלי עצירה מיידית
    final code = BlockPython(M5MotorConfig(speed: 50)).compile([Block(BlockType.action, action: RobotAction.forwardNonStop), Block(BlockType.wait, seconds: 3)]);
    expect(code, contains('_rk_motors('));
  });

  test('קישור השיתוף קבוע ורב־פעמי', () {
    expect(WhatsAppShare.downloadUrl, contains('/releases/latest/download/'));
  });
}
