import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/auth/pin_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('מכשיר חדש מקבל את התלמידים מהענן, מחיקה ועדכון אחרון מנצחים', () async {
    SharedPreferences.setMockInitialValues({});
    // מכשיר א: יוצר תלמידים
    final a = await PinStore.open();
    final dana = await a.addPlayer('דנה', 1);
    await a.setPin(dana, '1234');
    final yossi = await a.addPlayer('יוסי', 2);
    final cloud = a.syncPayload();

    // מכשיר ב: חדש לגמרי
    SharedPreferences.setMockInitialValues({});
    final b = await PinStore.open();
    expect(b.players, isEmpty);
    expect(await b.mergeRemote(cloud, a.adminPayload()), isTrue);
    expect(b.players.map((p) => p.name), containsAll(['דנה', 'יוסי']));
    // הקוד של דנה עובד גם במכשיר ב
    expect(b.logic.check(b.players.firstWhere((p) => p.id == dana.id), '1234', DateTime.now()), PinResult.ok);

    // מכשיר א מוחק את יוסי ומשנה שם לדנה → מגיע למכשיר ב
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await a.removePlayer(yossi);
    await a.rename(dana, 'דנה כ.');
    await b.mergeRemote(a.syncPayload(), null);
    expect(b.players.map((p) => p.name), ['דנה כ.']);
    // מידע ישן לא דורס חדש
    expect(await b.mergeRemote(cloud, null), isFalse);
    expect(b.players.single.name, 'דנה כ.');
  });
}
