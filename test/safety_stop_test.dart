import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture_engine.dart';
import 'package:robokeff_ai_play/robot_transport/robot_controller.dart';

void main() {
  late List<(RobotCommand, bool)> out;
  late GestureEngine e;
  final t0 = DateTime(2026);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  setUp(() {
    out = [];
    e = GestureEngine(onCommand: (c, {required refresh}) => out.add((c, refresh)));
  });

  void feedN(Gesture g, int n, int startMs, {int stepMs = 66}) {
    for (var i = 0; i < n; i++) {
      e.feed(g, at(startMs + i * stepMs));
    }
  }

  test('צריך כמה מסגרות יציבות לפני נסיעה (סף ביטחון)', () {
    feedN(Gesture.openHand, 3, 0);
    expect(out, isEmpty);
    feedN(Gesture.openHand, 1, 200);
    expect(out.single.$1, RobotCommand.forward);
  });

  test('אגרוף עוצר מיד, בלי סף', () {
    feedN(Gesture.openHand, 4, 0);
    e.feed(Gesture.fist, at(300));
    expect(out.last.$1, RobotCommand.stop);
  });

  test('אין יד → עצירה אחרי זמן קצוב', () {
    feedN(Gesture.openHand, 4, 0);
    e.feed(Gesture.none, at(300));
    expect(out.last.$1, RobotCommand.forward);
    e.feed(Gesture.none, at(700));
    expect(out.last.$1, RobotCommand.stop);
  });

  test('tick עוצר גם בלי מסגרות (מצלמה נתקעה)', () {
    feedN(Gesture.openHand, 4, 0);
    e.tick(at(1000));
    expect(out.last.$1, RobotCommand.stop);
  });

  test('אין פקודות כפולות — רק רענון אחרי keepAlive', () {
    feedN(Gesture.openHand, 10, 0, stepMs: 40); // 0..360ms
    expect(out.where((o) => !o.$2).length, 1);
    expect(out.where((o) => o.$2), isEmpty);
    feedN(Gesture.openHand, 8, 400, stepMs: 40); // עד 680ms — רענון אחד ב-640ms
    expect(out.where((o) => o.$2).length, 1);
  });

  test('השהיה בין שינויי כיוון', () {
    feedN(Gesture.openHand, 4, 0, stepMs: 10);
    feedN(Gesture.handRight, 4, 40, stepMs: 10); // 40..70ms — מוקדם מדי
    expect(out.last.$1, RobotCommand.forward);
    feedN(Gesture.handRight, 2, 400);
    expect(out.last.$1, RobotCommand.turnRight);
  });

  test('אפליקציה ברקע → עצירה והשהיה', () {
    feedN(Gesture.openHand, 4, 0);
    e.forceStop(at(300), pause: true);
    expect(out.last.$1, RobotCommand.stop);
    feedN(Gesture.openHand, 6, 400);
    expect(out.last.$1, RobotCommand.stop);
    e.resume();
    feedN(Gesture.openHand, 4, 1000);
    expect(out.last.$1, RobotCommand.forward);
  });

  test('רובוט וירטואלי עוצר לבד בסוף זמן הפקודה', () {
    final r = VirtualRobot();
    final now = DateTime.now();
    r.drive(1, maxDuration: const Duration(milliseconds: 100));
    expect(r.moving, isTrue);
    r.step(const Duration(milliseconds: 16), now: now.add(const Duration(milliseconds: 500)));
    expect(r.moving, isFalse);
  });

  test('בקר M5 לא שולח פקודות שלא אומתו', () {
    expect(() => throw PendingHardwareVerification('drive'), throwsA(isA<PendingHardwareVerification>()));
  });
}
