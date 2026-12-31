import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'pin_store.dart';

/// סנכרון תלמידים וקוד מנהל בין מכשירים (Supabase, לפי "קוד מוסד" סודי).
/// מכשיר שלא מחובר למוסד לא מקבל שמות של אחרים: הוא רק רושם את התלמידים שלו ושואל אם אושרו.
/// בלי אינטרנט — עובדים עם העותק שבטלפון, ומסתנכרנים כשהחיבור חוזר.
class CloudSync {
  static const _url = 'https://jgyoclrqkcblnjosxihu.supabase.co/rest/v1/rpc';
  static const publicKey = _key; // המפתח הציבורי (anon), גם למאגר המשותף
  static const _key =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpneW9jbHJxa2NibG5qb3N4aWh1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjczNTIxOTIsImV4cCI6MjA4MjkyODE5Mn0.TsyA61mtoL_361AT4L6-8tX9dhEmwrPKtfyHqRnQ0hc';

  final PinStore store;
  CloudSync(this.store) {
    store.onChanged = schedule;
  }

  /// מתעדכן אחרי כל סנכרון — המסכים מאזינים ומתרעננים.
  final version = ValueNotifier<int>(0);
  String status = '';
  DateTime? lastOk;
  /// כמה תלמידים יש בענן במוסד הזה (אחרי הסנכרון האחרון).
  int cloudCount = 0;
  bool _busy = false, _again = false;
  Timer? _t;

  /// קוד המוסד. ריק במכשיר לא מחובר.
  String get org => store.orgCode ?? '';
  Future<void> setOrg(String o) async {
    await store.setOrgCode(o);
    await sync();
  }

  Future<dynamic> _rpc(String fn, Map<String, dynamic> body) async {
    final r = await http.post(Uri.parse('$_url/$fn'), headers: _headers, body: jsonEncode(body)).timeout(const Duration(seconds: 12));
    if (r.statusCode != 200) throw Exception('$fn ${r.statusCode}');
    return jsonDecode(r.body);
  }

  /// בודק קוד מוסד בלי לשמור אותו: true = קיים, false = לא נמצא, null = אין חיבור.
  Future<bool?> orgExists(String code) async {
    try {
      final j = await _rpc('aikeff_pull', {'p_org': code.trim().toLowerCase()}) as Map<String, dynamic>;
      return (j['players'] as List? ?? []).isNotEmpty || j['admin'] != null;
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } catch (_) {
      return false; // השרת דחה את הקוד
    }
  }

  /// מכשיר שהיה מחובר לפני גרסה 0.1.89 חוזר למוסד עם קוד המנהל.
  /// מחזיר: ok, choose_new (צריך לקבוע קוד מנהל חדש), wrong, locked, unknown_device, offline.
  Future<String> claim(String pin, {String? newPin}) async {
    try {
      final j = await _rpc('aikeff_claim', {
        'p_proof': [
          for (final p in store.players)
            if (p.pinHash != null) {'id': p.id, 'pinHash': p.pinHash},
        ],
        'p_admin_hash': hashPin('admin', pin),
        'p_new_admin_hash': newPin == null ? null : hashPin('admin', newPin),
      }) as Map<String, dynamic>;
      final state = j['state'] as String;
      if (state == 'ok') {
        await store.adoptAdminPin(newPin ?? pin);
        await setOrg(j['code'] as String);
      }
      return state;
    } catch (e) {
      debugPrint('claim: $e');
      return 'offline';
    }
  }

  /// תלמיד במכשיר לא מחובר מקיש קוד שהמנהל קבע לו: השרת בודק אם הוא נכון.
  Future<bool> tryChangedPin(Player p, String pin) async {
    final h = hashPin(p.id, pin);
    try {
      final r = await _rpc('aikeff_guest', {
        'p_players': [
          {'id': p.id, 'name': p.name, 'color': p.color, 'pinHash': h, 'entries': p.entries},
        ],
      }) as List<dynamic>;
      final st = (r.firstOrNull as Map<String, dynamic>?)?['state'];
      if (st != 'approved' && st != 'pending') return false;
      await store.adoptPinHash(p, h);
      await store.applyGuestStates(r);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _guestSync() async {
    final mine = store.guestPayload();
    if (mine.isEmpty) {
      status = '';
      return;
    }
    final r = await _rpc('aikeff_guest', {'p_players': mine.take(40).toList()}) as List<dynamic>;
    await store.applyGuestStates(r);
    lastOk = DateTime.now();
    status = store.visiblePlayers.any((p) => !p.approved) ? 'ההרשמה נשלחה. מחכים לאישור המנהל' : 'מעודכן ✓';
  }

  Map<String, String> get _headers => {'apikey': _key, 'Authorization': 'Bearer $_key', 'Content-Type': 'application/json'};

  /// שינוי במכשיר → שולחים לענן אחרי שנייה (כמה שינויים יחד).
  void schedule() {
    _t?.cancel();
    _t = Timer(const Duration(seconds: 1), sync);
  }

  Future<bool> sync() async {
    if (_busy) {
      _again = true;
      return false;
    }
    _busy = true;
    try {
      if (!store.linked) {
        await _guestSync();
        return true;
      }
      final j = await _rpc('aikeff_pull', {'p_org': org}) as Map<String, dynamic>;
      final ids = {
        for (final p in (j['players'] as List? ?? []).cast<Map<String, dynamic>>())
          if (p['deleted'] != true) p['id'],
      }..addAll(store.players.map((p) => p.id));
      await store.mergeRemote(j['players'] as List? ?? [], j['admin'] as Map<String, dynamic>?);
      await _rpc('aikeff_push', {'p_org': org, 'p_players': store.syncPayload(), 'p_admin': store.adminPayload()});
      lastOk = DateTime.now();
      cloudCount = ids.length;
      status = 'מסונכרן ✓ · $cloudCount תלמידים בענן';
      return true;
    } catch (e) {
      status = 'אין חיבור לענן — עובדים מהטלפון';
      debugPrint('sync: $e');
      return false;
    } finally {
      _busy = false;
      version.value++;
      if (_again) {
        _again = false;
        schedule();
      }
    }
  }
}
