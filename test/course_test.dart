import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/blocks.dart';
import 'package:robokeff_ai_play/blocks/python.dart';
import 'package:robokeff_ai_play/blocks/course.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';

void main() {
  test('הקורס כולל 30 שיעורים ממוספרים', () {
    expect(course.length, 30);
    for (var i = 0; i < 30; i++) {
      expect(course[i].n, i + 1);
      expect(course[i].program().blocks, isNotEmpty);
    }
  });

  test('כל שיעור מתקמפל לפייתון', () {
    for (final l in course) {
      final code = BlockPython(M5MotorConfig()).compile(l.program().blocks);
      expect(code, isNotEmpty, reason: l.title);
    }
  });

  test('בבלוקים ימינה/שמאלה = פנייה מחושבת במעלות', () {
    final code = BlockPython(M5MotorConfig()).compile([Block(BlockType.action, action: RobotAction.right)]);
    expect(code, contains('_rk_turn'));
  });

  test('משתמש חדש מתחיל בלי תוכניות', () {
    expect(BlockProgram.decodeAll(null), isEmpty);
  });
}
