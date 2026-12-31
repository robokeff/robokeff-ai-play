import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'led_drawing.dart';
import 'melody.dart';

/// המאגר המשותף של Aikeff ושל האתר קליקסכיף: מנגינות וציורי לד לכולם (Supabase).
/// צד השרת: supabase/clics_library.sql במאגר clics-editor. כל אחד קורא; שינוי רק עם סיסמת הניהול של האתר.
/// בלי אינטרנט — עובדים עם העותק האחרון שבטלפון.
class SharedLibrary {
  static const cacheKey = 'robokeff-shared-library-v1';
  static const _url = 'https://jgyoclrqkcblnjosxihu.supabase.co/rest/v1/rpc';

  final SharedPreferences prefs;
  final String apiKey;
  final http.Client _client;
  SharedLibrary(this.prefs, this.apiKey, {http.Client? client}) : _client = client ?? http.Client() {
    try {
      _use(jsonDecode(prefs.getString(cacheKey) ?? '{}'));
    } catch (_) {/* עותק פגום: מתחילים ריק */}
  }

  List<Melody> melodies = [];
  List<LedDrawing> drawings = [];

  /// מתעדכן כשמגיע תוכן חדש. המסכים מאזינים.
  final version = ValueNotifier<int>(0);

  /// פריט לא תקין לא מפיל את השאר.
  static List<T> _clean<T>(dynamic list, T Function(Map<String, dynamic>) read) {
    final out = <T>[];
    if (list is List) {
      for (final e in list) {
        try {
          out.add(read(e as Map<String, dynamic>));
        } catch (_) {}
      }
    }
    return out;
  }

  void _use(dynamic j) {
    if (j is! Map<String, dynamic>) return;
    melodies = _clean(j['melodies'], Melody.fromJson);
    drawings = _clean(j['drawings'], LedDrawing.fromJson);
  }

  Future<void> _store(dynamic j) async {
    _use(j);
    version.value++;
    await prefs.setString(cacheKey, jsonEncode(j));
  }

  Future<dynamic> _rpc(String fn, Map<String, dynamic> body) async {
    final r = await _client
        .post(Uri.parse('$_url/$fn'), headers: {'apikey': apiKey, 'Authorization': 'Bearer $apiKey', 'Content-Type': 'application/json'}, body: jsonEncode(body))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) throw Exception('$fn ${r.statusCode}');
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<void> refresh() async {
    try {
      await _store(await _rpc('clics_library_get', {}));
    } catch (e) {
      debugPrint('shared library: $e');
    }
  }

  Future<String?> addMelody(String password, Melody m) => _set(password, 'melody', m.name, m.toJson());
  Future<String?> addDrawing(String password, LedDrawing d) => _set(password, 'drawing', d.name, d.toJson());

  /// מחזיר null כשנשמר, או הודעת שגיאה בעברית.
  Future<String?> _set(String password, String kind, String name, Map<String, dynamic> item) async {
    try {
      final r = await _rpc('clics_library_set', {
        'p_admin': password,
        'p_items': [
          {'kind': kind, 'name': name, 'item': item},
        ],
      }) as Map<String, dynamic>;
      switch (r['state']) {
        case 'ok':
          await _store(r['library']);
          return null;
        case 'wrong':
          return 'סיסמת הניהול שגויה';
        case 'locked':
          return 'היו יותר מדי ניסיונות. נסו שוב בעוד שעה.';
        case 'full':
          return 'המאגר המשותף מלא: עד 300 פריטים מכל סוג';
        default:
          return 'השמירה למאגר המשותף לא הצליחה';
      }
    } on TimeoutException {
      return 'אין חיבור לאינטרנט. נסו שוב.';
    } on http.ClientException {
      return 'אין חיבור לאינטרנט. נסו שוב.';
    } catch (e) {
      debugPrint('shared library: $e');
      return 'השמירה למאגר המשותף לא הצליחה';
    }
  }
}
