import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/blocks.dart';
import 'package:robokeff_ai_play/blocks/python.dart';
import 'package:robokeff_ai_play/blocks/runner.dart';
import 'package:robokeff_ai_play/game_engine/actions.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';

class FakeHost extends BlockHost {
  final log = <String>[];
  double distance = 100;
  bool touch = false;
  int distanceReads = 0;
  @override
  Future<void> action(Block b) async => log.add(b.type == BlockType.action ? b.action.name : b.type.name);
  @override
  Future<void> led(int code) async => log.add('led$code');
  @override
  Future<void> delay(Duration d) async {}
  @override
  Future<double?> sensor(SensorKind k) async {
    if (k == SensorKind.distance) {
      distanceReads++;
      if (distanceReads >= 3) distance = 10; // מכשול מתקרב
      return distance;
    }
    if (k == SensorKind.touchLeft) return touch ? 1 : 0;
    return null;
  }
}

void main() {
  test('לולאת חזור 3 פעמים', () async {
    final h = FakeHost();
    await BlockRunner(h).run([
      Block(BlockType.repeat, times: 3, body: [Block(BlockType.action, action: RobotAction.wave)])
    ]);
    expect(h.log.where((x) => x == 'wave').length, 3);
    expect(h.log.last, 'stop'); // תמיד עוצר בסוף
  });

  test('חכה עד שהמרחק קטן מ-15', () async {
    final h = FakeHost();
    await BlockRunner(h).run([
      Block(BlockType.motorOn),
      Block(BlockType.waitUntil, sensor: SensorKind.distance, cmp: Cmp.less, value: 15),
      Block(BlockType.led, led: 1),
    ]);
    expect(h.distanceReads, 3);
    expect(h.log, containsAllInOrder(['motorOn', 'led1', 'stop']));
  });

  test('אם … אחרת לפי מגע', () async {
    final h = FakeHost()..touch = true;
    final prog = [
      Block(BlockType.ifSensor, sensor: SensorKind.touchLeft, value: 1, body: [Block(BlockType.led, led: 1)], elseBody: [Block(BlockType.led, led: 3)])
    ];
    await BlockRunner(h).run(prog);
    expect(h.log, contains('led1'));
    final h2 = FakeHost();
    await BlockRunner(h2).run(prog);
    expect(h2.log, contains('led3'));
  });

  test('לולאה לתמיד נעצרת במגבלת הצעדים', () async {
    final h = FakeHost();
    final r = BlockRunner(h, maxSteps: 50);
    await r.run([
      Block(BlockType.forever, body: [Block(BlockType.beep)])
    ]);
    expect(r.stoppedBecause, isNotNull);
    expect(h.log.last, 'stop');
  });

  test('חיישן לא מחובר — התנאי לא מתקיים', () async {
    final h = FakeHost();
    await BlockRunner(h).run([
      Block(BlockType.ifSensor, sensor: SensorKind.tiltX, cmp: Cmp.greater, value: 10, body: [Block(BlockType.led, led: 7)])
    ]);
    expect(h.log, isNot(contains('led7')));
  });

  test('שמירה וטעינה', () {
    for (final p in BlockProgram.examples()) {
      final back = BlockProgram.decodeAll(BlockProgram.encodeAll([p])).single;
      expect(back.toJson(), p.toJson());
    }
    expect(BlockProgram.decodeAll('junk'), isNotEmpty);
  });

  test('התרגום לפייתון כולל מגבלת זמן, לולאות ו-finally', () {
    final code = BlockPython(M5MotorConfig()).compile(BlockProgram.examples()[1].blocks);
    expect(code, contains('_rk_check'));
    expect(code, contains('while not (_rk_read(lambda: sensor.GetHCSR04Data(1)) < 15)'));
    expect(code, contains('finally:'));
    expect(code, contains('_rk_motors(40, -40)')); // קדימה = מנועים מנוגדים
  });

  test('כל תוכניות הדוגמה מתורגמות לפייתון תקין', () async {
    final py = await Process.run('python3', ['--version']);
    if (py.exitCode != 0) return; // אין פייתון בסביבה
    final dir = Directory.systemTemp.createTempSync('rk');
    final all = [
      ...BlockProgram.examples(),
      BlockProgram('הכול', [
        Block(BlockType.repeat, times: 2, body: [
          Block(BlockType.forever, body: [
            Block(BlockType.ifSensor, sensor: SensorKind.color, cmp: Cmp.equal, value: 3, body: [Block(BlockType.stop)]),
          ]),
        ]),
        Block(BlockType.ifSensor, sensor: SensorKind.touchRight, value: 0),
        Block(BlockType.motorOn, motor: RobotCommand.turnLeft),
        for (final a in RobotAction.values) Block(BlockType.action, action: a),
      ]),
    ];
    for (final (i, p) in all.indexed) {
      final f = File('${dir.path}/p$i.py')..writeAsStringSync(BlockPython(M5MotorConfig()).compile(p.blocks));
      final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
      expect(r.exitCode, 0, reason: '${p.name}: ${r.stderr}');
    }
  });

  test('צבע חופשי כמו באתר', () {
    final code = M5Repl.rgbMix(128, 64, 32);
    expect(code, contains('range(100)'));
    expect(code, contains('SetFullColorLed(1, 7)'));
    expect(code, contains('SetFullColorLed(1, 4)'));
    expect(code, contains('SetFullColorLed(1, 1)'));
    expect(code.trim().endsWith('sensor.SetFullColorLed(1, 0)'), isTrue);
  });

  test('קריאת חיישנים', () {
    final v = M5Repl.parseSensors('xx ROBOKEFF_M5_SENSORS:dist=23.5,tilt0=-4,color=error,btnL=True,btnR=False\r\n');
    expect(v['dist'], 23.5);
    expect(v['tilt0'], -4);
    expect(v['color'], isNull);
    expect(v['btnL'], 1);
    expect(v['btnR'], 0);
    expect(M5Repl.parseSensors('nothing'), isEmpty);
  });

  test('תוכנית לבקר בלי מודול time (רק rcu.SetWaitForTime שנבדק ברובוט)', () {
    final code = BlockPython(M5MotorConfig()).compile([Block(BlockType.action, action: RobotAction.forward), Block(BlockType.wait, seconds: 1)]);
    expect(code, isNot(contains('import time')));
    expect(code, contains('rcu.SetWaitForTime(0.05)'));
  });
}
