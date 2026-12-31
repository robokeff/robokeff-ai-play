import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:robokeff_ai_play/auth/pin_store.dart';
import 'package:robokeff_ai_play/main.dart' as m;
import 'package:robokeff_ai_play/media/led_drawing.dart';
import 'package:robokeff_ai_play/media/melody.dart';
import 'package:robokeff_ai_play/media/shared_library.dart';
import 'package:robokeff_ai_play/ui/gallery_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response _json(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200);

void main() {
  final song = Melody.presets.first.toJson(), heart = LedDrawing.presets[1].toJson();

  test('קריאה מהמאגר, דילוג על פריט פגום ועותק בטלפון', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final lib = SharedLibrary(prefs, 'k', client: MockClient((r) async {
      expect(r.url.path, endsWith('/clics_library_get'));
      return _json({
        'melodies': [song, {'type': 'junk'}],
        'drawings': [5, heart],
      });
    }));
    await lib.refresh();
    expect(lib.melodies.single.name, 'נצנץ כוכב קטן');
    expect(lib.drawings.single.name, 'לב');
    final offline = SharedLibrary(prefs, 'k', client: MockClient((_) async => http.Response('', 404)));
    await offline.refresh();
    expect(offline.melodies.length, 1);
    expect(offline.drawings.length, 1);
  });

  test('שמירה לכולם שולחת סיסמה ופריט, ושגיאה חוזרת בעברית', () async {
    SharedPreferences.setMockInitialValues({});
    final lib = SharedLibrary(await SharedPreferences.getInstance(), 'k', client: MockClient((r) async {
      final b = jsonDecode(r.body) as Map<String, dynamic>;
      if (b['p_admin'] != 'good') return _json({'state': 'wrong'});
      final e = (b['p_items'] as List).single as Map<String, dynamic>;
      expect(e['kind'], 'drawing');
      return _json({
        'state': 'ok',
        'library': {'melodies': [], 'drawings': [e['item']]},
      });
    }));
    expect(await lib.addDrawing('bad', LedDrawing.presets.first), 'סיסמת הניהול שגויה');
    expect(lib.drawings, isEmpty);
    expect(await lib.addDrawing('good', LedDrawing.presets.first), isNull);
    expect(lib.drawings.single.name, 'חיוך');
  });

  testWidgets('המאגר המשותף מופיע בגלריה, וכפתור השמירה שואל סיסמה', (t) async {
    SharedPreferences.setMockInitialValues({
      SharedLibrary.cacheKey: jsonEncode({
        'melodies': [{...song, 'name': 'שיר משותף'}],
        'drawings': [{...heart, 'name': 'ציור משותף'}],
      }),
    });
    m.app = m.AppState(await PinStore.open());
    await t.binding.setSurfaceSize(const Size(700, 3200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    Widget page(int tab) => MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: GalleryScreen(key: ValueKey(tab), initialTab: tab)));
    await t.pumpWidget(page(0));
    await t.pump();
    await t.tap(find.text('ציור משותף'));
    await t.pump();
    await t.ensureVisible(find.text('למאגר המשותף'));
    await t.tap(find.text('למאגר המשותף'));
    await t.pumpAndSettle();
    expect(find.text('שמירת "ציור משותף" לכולם'), findsOneWidget);
    await t.tap(find.text('ביטול').last); // הראשון הוא "ביטול" של הציור
    await t.pumpAndSettle();
    await t.pumpWidget(page(1));
    await t.pumpAndSettle();
    expect(find.text('שיר משותף'), findsOneWidget);
  });
}
