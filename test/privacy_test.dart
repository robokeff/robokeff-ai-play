import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robokeff_ai_play/auth/cloud_sync.dart';
import 'package:robokeff_ai_play/auth/pin_store.dart';
import 'package:robokeff_ai_play/main.dart' as m;
import 'package:robokeff_ai_play/ui/link_screen.dart';
import 'package:robokeff_ai_play/ui/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> kid(String id, String name, String pin, {bool approved = true}) =>
    {'id': id, 'name': name, 'color': 0xFF2457F5, 'pinHash': hashPin(id, pin), 'approved': approved, 'entries': 3, 'updatedAt': 5};

/// שרת מדומה: רושם את הקריאות ומחזיר תשובה לפי שם הפונקציה.
Future<T> withServer<T>(Map<String, dynamic Function(Map<String, dynamic>)> fns, List<(String, Map<String, dynamic>)> calls, Future<T> Function() body) =>
    http.runWithClient(
        body,
        () => MockClient((r) async {
              final fn = r.url.pathSegments.last;
              final b = jsonDecode(r.body) as Map<String, dynamic>;
              calls.add((fn, b));
              final f = fns[fn];
              if (f == null) return http.Response('{"message":"access code required"}', 400);
              return http.Response.bytes(utf8.encode(jsonEncode(f(b))), 200);
            }));

final legacyPrefs = {
  'players_v1': jsonEncode([kid('1700000000000001', 'דנה', '1234'), kid('1700000000000002', 'יוסי', '5678')]),
};

void main() {
  test('הורדה חדשה: לא מבקשת מהשרת כלום ולא רואה אף תלמיד', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await PinStore.open();
    final calls = <(String, Map<String, dynamic>)>[];
    await withServer({}, calls, () => CloudSync(s).sync());
    expect(calls, isEmpty);
    expect(s.visiblePlayers, isEmpty);
    expect(s.linked, isFalse);
    expect(s.logic.adminHash, isNull);
  });

  test('הרשמה במכשיר פרטי: נשלח רק התלמיד עצמו, והאישור חוזר', () async {
    SharedPreferences.setMockInitialValues({});
    final s = await PinStore.open();
    final p = await s.addPlayer('נועה', 1, approved: false);
    await s.addMine(p);
    await s.setPin(p, '4321');
    final calls = <(String, Map<String, dynamic>)>[];
    final c = CloudSync(s);
    var state = 'pending';
    await withServer({'aikeff_guest': (_) => [{'id': p.id, 'state': state, 'name': 'נועה'}]}, calls, () async {
      await c.sync();
      expect(s.players.single.approved, isFalse);
      state = 'approved';
      await c.sync();
    });
    expect(s.players.single.approved, isTrue);
    expect(calls.map((e) => e.$1).toSet(), {'aikeff_guest'});
    expect((calls.first.$2['p_players'] as List).single['id'], p.id);
  });

  test('עדכון ממכשיר ישן: שום תלמיד לא נמחק, אבל השמות לא מוצגים', () async {
    SharedPreferences.setMockInitialValues({...legacyPrefs, 'org_code_v1': 'robokeff'});
    final s = await PinStore.open();
    expect(s.players.length, 2);
    expect(s.visiblePlayers, isEmpty);
    expect(s.hasHiddenPlayers, isTrue);
    expect(s.findHidden('דנ'), isEmpty);
    expect(s.findHidden(' דנה ').single.id, '1700000000000001');
    // אחרי שדנה נכנסת, רק היא נשלחת ורק היא מוצגת
    await s.addMine(s.players.first);
    expect(s.guestPayload().map((e) => e['id']), ['1700000000000001']);
    expect((await PinStore.open()).players.length, 2);
  });

  test('איפוס קוד על ידי המנהל מגיע למכשיר פרטי', () async {
    SharedPreferences.setMockInitialValues({...legacyPrefs, 'my_players_v1': ['1700000000000001']});
    final s = await PinStore.open();
    await s.applyGuestStates([{'id': '1700000000000001', 'state': 'reset'}]);
    final p = s.visiblePlayers.single;
    expect(p.pinHash, isNull);
    await s.setPin(p, '1111');
    expect(s.guestPayload().single['newPin'], isTrue);
    await s.applyGuestStates([{'id': p.id, 'state': 'approved', 'name': 'דנה'}]);
    expect(s.guestPayload().single['newPin'], isFalse);
  });

  test('מכשיר ישן חוזר למוסד עם קוד מנהל חדש ורואה את כולם', () async {
    SharedPreferences.setMockInitialValues(legacyPrefs);
    final s = await PinStore.open();
    final calls = <(String, Map<String, dynamic>)>[];
    final newHash = hashPin('admin', '7306');
    await withServer({
      'aikeff_claim': (b) => b['p_new_admin_hash'] == null ? {'state': 'choose_new'} : {'state': 'ok', 'code': 'rk-aaaa-bbbb-cccc'},
      'aikeff_pull': (b) => {
            'players': [kid('1700000000000003', 'רון', '1111')],
            'admin': {'hash': newHash, 'updatedAt': 99},
          },
      'aikeff_push': (_) => 3,
    }, calls, () async {
      final c = CloudSync(s);
      expect(await c.claim('0001'), 'choose_new');
      expect(s.linked, isFalse);
      expect(await c.claim('0001', newPin: '7306'), 'ok');
    });
    expect(s.linked, isTrue);
    expect(s.visiblePlayers.length, 3);
    expect(s.logic.isAdmin('7306'), isTrue);
    expect(calls.firstWhere((e) => e.$1 == 'aikeff_pull').$2['p_org'], 'rk-aaaa-bbbb-cccc');
  });

  test('קוד מנהל ישן שמור לא נשלח לענן ולא נקלט ממנו', () async {
    SharedPreferences.setMockInitialValues({'org_code_v1': 'rk-aaaa-bbbb-cccc', 'admin_hash_v1': retiredAdminHash});
    final s = await PinStore.open();
    expect(s.adminPayload(), isNull);
    await s.mergeRemote([], {'hash': retiredAdminHash, 'updatedAt': 999});
    expect(s.logic.adminHash, isNull);
  });

  testWidgets('מסך כניסה במכשיר שעודכן: אין שמות, ושם מדויק מוצא את התלמיד', (t) async {
    SharedPreferences.setMockInitialValues(legacyPrefs);
    m.app = m.AppState(await PinStore.open());
    await t.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: LoginScreen())));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('דנה'), findsNothing);
    expect(find.text('יוסי'), findsNothing);
    await t.enterText(find.byType(TextField), 'יוסי');
    await t.pump();
    expect(find.text('דנה'), findsNothing);
    expect(find.text('יוסי'), findsNWidgets(2)); // בשדה ובכרטיס
    expect(t.takeException(), isNull);
  });

  testWidgets('מורה/מנהל במכשיר לא מחובר: מסך חיבור, לא ניהול', (t) async {
    SharedPreferences.setMockInitialValues({});
    m.app = m.AppState(await PinStore.open());
    await t.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: AdminGate())));
    await t.pump();
    expect(find.text('חיבור המכשיר למוסד'), findsOneWidget);
    expect(find.text('המכשיר היה מחובר לפני העדכון'), findsNothing);
    await t.enterText(find.byType(TextField), 'robo');
    await t.tap(find.text('חיבור'));
    await t.pump();
    expect(find.textContaining('קצר מדי'), findsOneWidget);
  });

  testWidgets('גם "כניסת מורה" ממסך התלמידים לא נפתחת במכשיר לא מחובר', (t) async {
    SharedPreferences.setMockInitialValues(legacyPrefs);
    m.app = m.AppState(await PinStore.open());
    await t.pumpWidget(const MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: LoginScreen())));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('כניסת מורה / מנהל'));
    await t.pumpAndSettle();
    expect(find.text('חיבור המכשיר למוסד'), findsOneWidget);
    expect(find.text('המכשיר היה מחובר לפני העדכון'), findsOneWidget);
  });
}
