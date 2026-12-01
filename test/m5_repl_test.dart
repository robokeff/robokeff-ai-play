import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_frames.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';

List<int> hex(String s) => s.split(' ').map((h) => int.parse(h, radix: 16)).toList();

void main() {
  final site = jsonDecode(File('docs/m5_site_protocol.json').readAsStringSync()) as Map<String, dynamic>;
  final commands = (site['commands'] as List).cast<Map<String, dynamic>>();

  test('החלוקה לחבילות של 20 בייטים זהה לאתר — בכל הפקודות', () {
    var checked = 0;
    for (final c in [...commands, ...(site['sensors'] as List).cast<Map<String, dynamic>>()]) {
      final py = c['python'] as String?;
      final chunks = (c['tx_ascii_chunks_hex'] as List?)?.cast<String>();
      if (py == null || chunks == null) continue;
      final ours = M5Repl.encode(py).expand((slice) => slice).toList();
      expect(ours.map((b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join(' ')).toList(), chunks, reason: c['name'] as String);
      checked++;
    }
    expect(checked, greaterThan(20));
  });

  test('מסגרות ההכנה של האתר', () {
    final setup = (site['setup_frames'] as List).cast<Map<String, dynamic>>();
    expect(M5Frames.build(0x81), hex(setup[0]['hex'] as String));
    expect(M5Frames.build(0x87), hex(setup[1]['hex'] as String));
    expect(M5Frames.build(0x90), hex(setup[2]['hex'] as String));
  });

  test('כניסה ועצירה ב-raw REPL כמו באתר', () {
    expect(M5Repl.enterSteps.map((s) => s.$1).toList(), [
      [0x0d, 0x03],
      [0x0d, 0x02],
      [0x01],
    ]);
    expect(M5Repl.interruptSteps.map((s) => s.$1).toList(), [
      [0x03, 0x03],
      [0x02],
      [0x01],
    ]);
  });

  test('תוכנית תנועה: נעצרת בסוף הזמן, וכשקוטעים אותה — התנועה ממשיכה חלק', () {
    final p = M5Repl.timedMotors(30, -30, 1.2);
    expect(p, contains('motor.SetMotor(1, 30)'));
    expect(p, contains('motor.SetMotor(2, -30)'));
    expect(p, contains('rcu.SetWaitForTime(1.20)'));
    expect(p.indexOf('rcu.SetWaitForTime(1.20)'), lessThan(p.indexOf('motor.SetMotorStop(1)')));
    expect(p, contains('motor.SetMotorStop(2)'));
    expect(p, contains('except KeyboardInterrupt'));
  });

  test('עצירה כוללת SetRcuStop', () => expect(M5Repl.stopAll, contains('rcu.SetRcuStop()')));

  test('זיהוי תשובות', () {
    expect(M5Repl.hasRawPrompt(ascii.encode('raw REPL; CTRL-B to exit\r\n>')), isTrue);
    expect(M5Repl.hasRawPrompt(ascii.encode('>>> ')), isFalse);
    final r = M5Repl.result([...ascii.encode('OKROBOKEFF_VALUE:42\r\n'), 4, 4, 0x3e])!;
    expect(r.stdout, contains('ROBOKEFF_VALUE:42'));
    expect(r.ok, isTrue);
    final e = M5Repl.result([...ascii.encode('OK'), 4, ...ascii.encode('Traceback'), 4, 0x3e])!;
    expect(e.ok, isFalse);
    expect(M5Repl.result(ascii.encode('OK partial')), isNull);
  });

  test('הגדרות מנועים: הגבלת מהירות, היפוך והחלפת יציאות', () {
    final c = M5MotorConfig(speed: 100, invertRight: false);
    expect(c.toPorts(1, 1), (100, 100)); // עד 100
    expect(c.toPorts(0.8, 0.8), (100, 100)); // גם כרטיסים ובלוקים מגיעים ל-100
    expect(M5MotorConfig(speed: 150, invertRight: false).toPorts(1, 1), (100, 100)); // מוגבל ל-100
    c.speed = 30;
    expect(c.toPorts(1, -1), (50, -50)); // פנייה במקום — במהירות הפנייה (ברירת מחדל 50)
    c.invertLeft = true;
    expect(c.toPorts(1, 1), (-30, 30));
    c.leftPort = 2;
    expect(c.toPorts(1, 0.5), (30, -30)); // חצי ומעלה = מהירות מלאה
  });

  test('לא שולחים מהירות חלשה מדי', () {
    final c = M5MotorConfig(speed: 40, invertRight: false);
    expect(c.toPorts(0.3, 0.3), (24, 24)); // צעד איטי
    expect(c.toPorts(0.8, 0.8), (40, 40)); // פקודות רגילות = כל המהירות מהסרגל
    expect(c.toPorts(0.05, 0), (20, 0)); // 4 עולה ל-20
    expect(c.toPorts(-0.1, 0), (-20, 0));
    expect(c.toPorts(1, 1), (40, 40));
    expect(M5MotorConfig().speed, 40);
  });

  test('ברירת מחדל: מנועים מנוגדים — קדימה = M1 ו-M2 הפוכים, פנייה = אותו כיוון', () {
    final c = M5MotorConfig(speed: 40);
    expect(c.toPorts(1, 1), (40, -40));
    expect(c.toPorts(1, -1), (50, 50)); // פנייה — מהירות הפנייה
    expect(M5MotorConfig.fromJson({}).invertRight, isTrue);
  });

  test('צבעי LED', () {
    expect(M5Repl.ledCode(0, 0, 0), 0);
    expect(M5Repl.ledCode(255, 0, 0), 1);
    expect(M5Repl.ledCode(0, 255, 0), 2);
    expect(M5Repl.ledCode(0, 0, 255), 3);
    expect(M5Repl.led(2), 'import sensor\nsensor.SetFullColorLed(1, 2)\n');
  });

  test('טקסט למסך מסונן', () => expect(M5Repl.screenText('Hi"; import os'), 'import rcu\nrcu.SetDisplayStr("Hi import os")\n'));

  test('יציאות החיישנים P1/P2/P3 נכנסות לקוד', () {
    M5Ports.fromJson({'distance': 2, 'tilt': 3, 'color': 1, 'led': 2});
    expect(M5Repl.sensorSnapshot, contains('GetHCSR04Data(2)'));
    expect(M5Repl.sensorSnapshot, contains('GetTiltAxis(3, 0)'));
    expect(M5Repl.led(4), contains('SetFullColorLed(2, 4)'));
    M5Ports.fromJson({});
    expect(M5Repl.led(4), contains('SetFullColorLed(1, 4)'));
  });

  test('חיישן מגע חיצוני לפי היציאה', () {
    M5Ports.fromJson({'touch': 3});
    expect(M5Repl.sensorSnapshot, contains('_rk_touch(3)'));
    expect(M5Repl.touchProbe, contains('(3)'));
    M5Ports.fromJson({});
  });

  test('פניות הפוכות לא הופכות את קדימה (ומעבר מהגדרה ישנה)', () {
    final c = M5MotorConfig(speed: 50); // M5 רגיל: מנועים במראה
    final fwd = c.toPorts(1, 1), right = c.toPorts(1, -1);
    c.swapTurns = true;
    expect(c.toPorts(1, 1), fwd); // קדימה לא השתנה
    expect(c.toPorts(1, -1), c.toPorts(-1, 1) == right ? isNot(right) : isNot(right));
    final old = M5MotorConfig.fromJson({'leftPort': 2, 'invertRight': true, 'speed': 50});
    expect(old.leftPort, 1);
    expect(old.swapTurns, isTrue);
    expect(old.toPorts(1, 1), fwd);
    expect(M5MotorConfig.fromJson(old.toJson()).swapTurns, isTrue);
  });
}
