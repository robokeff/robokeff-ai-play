import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'pin_store.dart';

/// סנכרון תלמידים וקוד מנהל בין מכשירים (Supabase, לפי "קוד מוסד").
/// בלי אינטרנט — עובדים עם העותק שבטלפון, ומסתנכרנים כשהחיבור חוזר.
class CloudSync {
  static const _url = 'https://jgyoclrqkcblnjosxihu.supabase.co/rest/v1/rpc';
  static const _key =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImpneW9jbHJxa2NibG5qb3N4aWh1Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjczNTIxOTIsImV4cCI6MjA4MjkyODE5Mn0.TsyA61mtoL_361AT4L6-8tX9dhEmwrPKtfyHqRnQ0hc';
  static const defaultOrg = 'robokeff';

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

  String get org => store.prefs.getString('org_code_v1') ?? defaultOrg;
  Future<void> setOrg(String o) async {
    await store.prefs.setString('org_code_v1', o.trim().toLowerCase());
    await sync();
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
      final pull = await http
          .post(Uri.parse('$_url/aikeff_pull'), headers: _headers, body: jsonEncode({'p_org': org}))
          .timeout(const Duration(seconds: 12));
      if (pull.statusCode != 200) throw Exception('pull ${pull.statusCode}');
      final j = jsonDecode(pull.body) as Map<String, dynamic>;
      final ids = {
        for (final p in (j['players'] as List? ?? []).cast<Map<String, dynamic>>())
          if (p['deleted'] != true) p['id'],
      }..addAll(store.players.map((p) => p.id));
      await store.mergeRemote(j['players'] as List? ?? [], j['admin'] as Map<String, dynamic>?);
      final push = await http
          .post(Uri.parse('$_url/aikeff_push'),
              headers: _headers, body: jsonEncode({'p_org': org, 'p_players': store.syncPayload(), 'p_admin': store.adminPayload()}))
          .timeout(const Duration(seconds: 12));
      if (push.statusCode != 200) throw Exception('push ${push.statusCode}');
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
