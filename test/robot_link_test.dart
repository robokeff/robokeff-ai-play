import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/python.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';
import 'package:robokeff_ai_play/robot_transport/m5_ble_controller.dart';
import 'package:robokeff_ai_play/vision/cards.dart';

import 'support/fake_m5.dart';

void main() {
  late M5BleController m5;
  late FakeM5 bot;
  setUp(() {
    m5 = M5BleController();
    bot = FakeM5(m5);
  });
  Future<void> ms(int n) => Future<void>.delayed(Duration(milliseconds: n));

  test('פנייה של 90° שמאלה וימינה מגיעה לרובוט ומסתיימת', () async {
    await m5.turnDegrees(-90);
    await m5.turnDegrees(90);
    expect(bot.log, ['turn left 90', 'done', 'turn right 90', 'done']);
  });

  test('"עצור" קוטע פנייה שרצה מיד, ולא מחכה לסוף שלה', () async {
    bot.turnMs = 5000;
    final job = m5.turnDegrees(-90);
    while (!bot.log.contains('turn left 90')) {
      await ms(10);
    }
    final t = Stopwatch()..start();
    await m5.stop();
    expect(t.elapsedMilliseconds, lessThan(1500));
    expect(bot.log.take(3), ['turn left 90', 'interrupted', 'stop']);
    await job; // לא נתקע
  });

  test('"עצור" בזמן ההעלאה — הפנייה לא מתחילה בכלל', () async {
    final job = m5.turnDegrees(-90);
    await ms(60);
    await m5.stop();
    await job;
    expect(bot.log.first, 'stop');
    expect(bot.log, isNot(contains('turn left 90')));
  });

  test('פנייה באמצע נסיעה: קודם עוצרים, כדי שלא ימשיך ישר בזמן ההעלאה', () async {
    await m5.drive(1, maxDuration: const Duration(seconds: 2));
    await m5.turnDegrees(-90);
    expect(bot.log, ['drive forward', 'interrupted', 'stop', 'done', 'turn left 90', 'done']);
  });

  test('תוכנית חדשה מחליפה תוכנית שרצה', () async {
    bot.turnMs = 5000;
    final first = m5.turnDegrees(90);
    while (!bot.log.contains('turn right 90')) {
      await ms(10);
    }
    bot.turnMs = 50;
    await m5.turnDegrees(-90);
    await first;
    expect(bot.log, ['turn right 90', 'interrupted', 'turn left 90', 'done']);
  });

  test('מהפנייה השנייה נשלחת שורה קצרה; אם הבקר אותחל — הכול נשלח שוב', () async {
    await m5.prepareTurns();
    expect(bot.log, isEmpty); // טעינה מראש לא מזיזה
    await m5.turnDegrees(90);
    expect(bot.programs.last.length, lessThan(160));
    bot.turnInMemory = false; // כיבו והדליקו את הבקר
    await m5.turnDegrees(-90);
    expect(bot.log, ['turn right 90', 'done', 'turn left 90', 'done']);
    await m5.turnDegrees(90);
    expect(bot.programs.last.length, lessThan(160));
  });

  test('כשהמקודדים לא זזים — האפליקציה יודעת שהפנייה לפי זמן', () async {
    bot.turnOutput = 'RKM:0:0:180\r\n';
    await m5.turnDegrees(90);
    expect(m5.turnByTime, isTrue);
    bot.turnOutput = 'RKT:178:180\r\nRKM:178:-178:180\r\n';
    await m5.turnDegrees(90);
    expect(m5.turnByTime, isFalse);
  });

  test('כיול: פנה 25° במקום 90° → הזמן גדל בהתאם, ונשאר בטווח', () {
    final c = M5MotorConfig();
    final before = M5Motion.turnSeconds(50, c.turnMotorDegrees(90));
    c.calibrateTurn(25);
    expect(c.turnCal, 3.6);
    expect(M5Motion.turnSeconds(50, c.turnMotorDegrees(90)), greaterThan(before * 3));
    c.calibrateTurn(20);
    expect(c.turnCal, M5MotorConfig.maxTurnCal);
    c.calibrateTurn(0); // בחירה לא הגיונית — לא משנה כלום
    expect(c.turnCal, M5MotorConfig.maxTurnCal);
    expect(M5MotorConfig.fromJson(c.toJson()).turnCal, M5MotorConfig.maxTurnCal);
  });

  test('בלי מקודד: זמן הפנייה ארוך מהזמן הישן שנתן כ-25° (פי 3 לפחות)', () {
    for (final v in [30, 50, 100]) {
      expect(M5Motion.turnSeconds(v, 180), greaterThan(3 * 180 / (v * 7.2)), reason: '$v');
    }
  });

  test('כרטיסי צורות נוסעים בזוויות הנכונות', () {
    List<String> turns(String code) => FakeM5.describe(BlockPython(M5MotorConfig()).compileSteps(cardFromQr('ROBOKEFF:$code')!.steps)).where((x) => x.startsWith('turn')).toList();
    expect(turns('SHAPE_SQUARE'), List.filled(4, 'turn right 90'));
    expect(turns('SHAPE_TRIANGLE'), List.filled(3, 'turn right 120'));
    expect(turns('SHAPE_STAR'), List.filled(5, 'turn right 144'));
    expect(turns('SHAPE_CIRCLE'), ['turn right 360']);
    expect(turns('SIGN_UTURN'), ['turn right 180']);
    expect(turns('ANIMAL_CAT'), ['turn left 360']);
  });
}
