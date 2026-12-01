import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/blocks.dart';
import 'package:robokeff_ai_play/blocks/runner.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';

/// מארח שמדמה דיבור: אחרי כמה בדיקות "שומעים" את המשפטים לפי הסדר.
class VoiceHost extends BlockHost {
  final log = <String>[];
  final List<String> said;
  int polls = 0;
  VoiceHost(this.said);
  @override
  Future<void> action(Block b) async {
    if (b.type == BlockType.action) log.add(b.action.name);
  }
  @override
  Future<void> led(int code) async {}
  @override
  Future<void> delay(Duration d) async {}
  @override
  Future<double?> sensor(SensorKind k) async => null;
  @override
  Future<bool> heard(String phrase) async {
    polls++;
    if (said.isNotEmpty && said.first == phrase && polls > 2) {
      said.removeAt(0);
      return true;
    }
    return false;
  }
}

void main() {
  test('🎤 חכה עד שאומרים — ואז ממשיכים', () async {
    final h = VoiceHost(['קדימה']);
    await BlockRunner(h).run([
      Block(BlockType.waitVoice, text: 'קדימה'),
      Block(BlockType.action, action: RobotAction.forward),
    ]);
    expect(h.log, ['forward']);
    expect(h.polls, greaterThan(2));
  });

  test('🎤 אם שומעים — מבצעים רק את מה שנאמר', () async {
    final h = VoiceHost(['ימינה']);
    h.polls = 10;
    await BlockRunner(h).run([
      Block(BlockType.ifVoice, text: 'שמאלה', body: [Block(BlockType.action, action: RobotAction.left)]),
      Block(BlockType.ifVoice, text: 'ימינה', body: [Block(BlockType.action, action: RobotAction.right)]),
    ]);
    expect(h.log, ['right']);
  });

  test('בלוקי קול נשמרים ומזוהים', () {
    final b = Block.fromJson(Block(BlockType.ifVoice, text: 'עצור', body: [Block(BlockType.stop)]).toJson());
    expect((b.type, b.text, b.body.length), (BlockType.ifVoice, 'עצור', 1));
    expect(usesVoice([Block(BlockType.forever, body: [b])]), isTrue);
    expect(usesVoice([Block(BlockType.beep)]), isFalse);
  });
}
