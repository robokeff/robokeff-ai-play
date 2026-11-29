import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/auth/pin_store.dart';
import 'package:robokeff_ai_play/update/updater.dart';

void main() {
  final now = DateTime(2026);
  final logic = PinLogic(PinStore.defaultAdminHash);
  final kid = Player(id: 'k1', name: 'נועה', color: 0, pinHash: hashPin('k1', '1234'));

  test('קוד מנהל 9985', () {
    expect(logic.isAdmin('9985'), isTrue);
    expect(logic.isAdmin('1234'), isFalse);
  });
  test('קוד נכון ושגוי', () {
    expect(logic.check(kid, '1234', now), PinResult.ok);
    expect(logic.check(kid, '0000', now), PinResult.wrong);
  });
  test('קוד מנהל עובד גם במסך של ילד', () => expect(logic.check(kid, '9985', now), PinResult.admin));
  test('נעילה אחרי 5 טעויות ושחרור אחרי דקה', () {
    final l = PinLogic(PinStore.defaultAdminHash);
    for (var i = 0; i < 4; i++) {
      expect(l.check(kid, '0000', now), PinResult.wrong);
    }
    expect(l.check(kid, '0000', now), PinResult.locked);
    expect(l.check(kid, '1234', now), PinResult.locked);
    expect(l.check(kid, '1234', now.add(const Duration(minutes: 2))), PinResult.ok);
  });
  test('קוד שאופס', () {
    final p = Player(id: 'k2', name: 'א', color: 0);
    expect(logic.check(p, '1111', now), PinResult.needsNewPin);
  });
  test('רק 4 ספרות', () {
    expect(isValidPin('1234'), isTrue);
    expect(isValidPin('123'), isFalse);
    expect(isValidPin('12a4'), isFalse);
  });
  test('הקוד לא נשמר כטקסט', () => expect(kid.pinHash!.contains('1234'), isFalse));
  test('מספר בנייה מתג', () {
    expect(Updater.buildFromTag('build-42'), 42);
    expect(Updater.buildFromTag('v1.0'), isNull);
  });
}
