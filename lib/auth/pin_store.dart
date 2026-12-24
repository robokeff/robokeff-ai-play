import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// פרופיל ילד. הקוד נשמר רק כ-hash עם salt, לא כטקסט.
class Player {
  final String id;
  String name;
  int color;
  String? pinHash; // null = יבחר קוד חדש בכניסה הבאה
  bool approved; // שחקן שנרשם לבד מחכה לאישור מנהל
  int entries; // כמה פעמים נכנס
  int updatedAt; // זמן השינוי האחרון (ms) — לסנכרון בין מכשירים
  Player({required this.id, required this.name, required this.color, this.pinHash, this.approved = true, this.entries = 0, this.updatedAt = 0});

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'color': color, 'pinHash': pinHash, 'approved': approved, 'entries': entries, 'updatedAt': updatedAt};
  factory Player.fromJson(Map<String, dynamic> j) => Player(
        id: j['id'] as String,
        name: j['name'] as String,
        color: (j['color'] as num).toInt(),
        pinHash: j['pinHash'] as String?,
        approved: j['approved'] as bool? ?? true, // שחקנים מגרסה קודמת — מאושרים
        entries: (j['entries'] as num?)?.toInt() ?? 0,
        updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
      );
}

enum PinResult { ok, wrong, locked, admin, needsNewPin, pending }

String hashPin(String salt, String pin) => sha256.convert(utf8.encode('robokeff:$salt:$pin')).toString();

/// קוד המנהל ההתחלתי של גרסאות עד 0.1.88 (כ-hash). בוטל: לא פותח את הניהול ואי אפשר לבחור בו.
const retiredAdminHash = '6d0f2795eb791eabb99d6c102063af70242b60ed662967fca929dbb293550896';
bool isRetiredAdminPin(String pin) => hashPin('admin', pin) == retiredAdminHash;

bool isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);

/// לוגיקת קודים — טהורה, בלי אחסון, כדי שאפשר לבדוק אותה.
class PinLogic {
  static const maxTries = 5;
  static const lockDuration = Duration(minutes: 1);
  /// null = למכשיר הזה אין קוד מנהל (לא מחובר למוסד, או שעוד לא נקבע קוד).
  final String? adminHash;
  final Map<String, int> _fails = {};
  final Map<String, DateTime> _lockedUntil = {};
  PinLogic(this.adminHash);

  bool isAdmin(String pin) => adminHash != null && !isRetiredAdminPin(pin) && hashPin('admin', pin) == adminHash;

  PinResult check(Player p, String pin, DateTime now) {
    final until = _lockedUntil[p.id];
    if (until != null && now.isBefore(until)) return PinResult.locked;
    if (isAdmin(pin)) {
      _fails.remove(p.id);
      return PinResult.admin;
    }
    if (p.pinHash == null) return PinResult.needsNewPin;
    if (hashPin(p.id, pin) == p.pinHash) {
      _fails.remove(p.id);
      return p.approved ? PinResult.ok : PinResult.pending;
    }
    final n = (_fails[p.id] ?? 0) + 1;
    _fails[p.id] = n;
    if (n >= maxTries) {
      _fails.remove(p.id);
      _lockedUntil[p.id] = now.add(lockDuration);
      return PinResult.locked;
    }
    return PinResult.wrong;
  }
}

class PinStore {
  /// השם של המוסד בגרסאות עד 0.1.88. הוא גלוי לכולם, ולכן כבר לא פותח את רשימת התלמידים.
  static const legacyOrg = 'robokeff';
  static const _kOrg = 'org_code_v1', _kMine = 'my_players_v1', _kGuest = 'guest_flags_v1';
  static const _kPlayers = 'players_v1', _kAdmin = 'admin_hash_v1', _kOpens = 'app_opens_v1';
  static const _kTomb = 'players_deleted_v1', _kAdminTs = 'admin_hash_ts_v1';

  /// נקרא אחרי כל שינוי — כדי לסנכרן לענן.
  void Function()? onChanged;

  /// תלמידים שנמחקו (id → זמן) — כדי שהמחיקה תגיע לכל המכשירים.
  Map<String, int> tombstones = {};
  int get _now => DateTime.now().millisecondsSinceEpoch;
  void _touch(Player p) => p.updatedAt = _now;

  final SharedPreferences prefs;
  late PinLogic logic;
  List<Player> players = [];
  PinStore._(this.prefs);

  // ---------------- מכשיר מחובר למוסד / מכשיר פרטי ----------------

  /// קוד המוסד הסודי, או null במכשיר שלא מחובר.
  String? get orgCode {
    final o = prefs.getString(_kOrg);
    return (o == null || o == legacyOrg) ? null : o;
  }

  /// רק מכשיר מחובר מציג את כל התלמידים ופותח את הניהול.
  bool get linked => orgCode != null;

  Future<void> setOrgCode(String code) async {
    await prefs.setString(_kOrg, code.trim().toLowerCase());
    _loadAdmin();
  }

  void _loadAdmin() {
    final h = prefs.getString(_kAdmin);
    logic = PinLogic(linked && h != retiredAdminHash ? h : null);
  }

  /// אחרי שהשרת אישר את קוד המנהל: שומרים אותו במכשיר. מה שבענן חדש יותר ומנצח.
  Future<void> adoptAdminPin(String pin) async {
    await prefs.setString(_kAdmin, hashPin('admin', pin));
    await prefs.setInt(_kAdminTs, 0);
    _loadAdmin();
  }

  /// תלמידים שנכנסו או נרשמו במכשיר הזה.
  Set<String> get mine => (prefs.getStringList(_kMine) ?? const <String>[]).toSet();
  Future<void> addMine(Player p) => prefs.setStringList(_kMine, {...mine, p.id}.toList());

  /// מי מופיע במסך הכניסה. במכשיר לא מחובר רואים רק את מי שהשתמש בו.
  List<Player> get visiblePlayers {
    if (linked) return players;
    final m = mine;
    return players.where((p) => m.contains(p.id)).toList();
  }

  /// יש במכשיר תלמידים שמורים שלא מוצגים (מכשיר שעודכן מגרסה ישנה).
  bool get hasHiddenPlayers => visiblePlayers.length < players.length;

  /// חיפוש לפי שם מלא ומדויק, כדי שתלמיד ותיק ייכנס בלי לחשוף שמות של אחרים.
  List<Player> findHidden(String name) {
    final q = name.trim();
    if (q.isEmpty) return const [];
    final m = mine;
    return players.where((p) => !m.contains(p.id) && p.name.trim() == q).toList();
  }

  /// שינוי קוד שהמנהל עשה לתלמיד של מכשיר לא מחובר: 'reset' = בוחרים קוד חדש, 'changed' = המנהל קבע קוד.
  Map<String, String> get guestFlags {
    try {
      return (jsonDecode(prefs.getString(_kGuest) ?? '{}') as Map<String, dynamic>).cast<String, String>();
    } catch (_) {
      return {};
    }
  }

  /// מה שולחים ממכשיר לא מחובר: רק את התלמידים שלו, בלי מחיקות ובלי קוד מנהל.
  List<Map<String, dynamic>> guestPayload() {
    final f = guestFlags;
    return [
      for (final p in visiblePlayers)
        if (p.pinHash != null)
          {'id': p.id, 'name': p.name, 'color': p.color, 'pinHash': p.pinHash, 'entries': p.entries, 'newPin': f[p.id] == 'reset'},
    ];
  }

  /// תשובת השרת על התלמידים של המכשיר: אושר, ממתין, נמחק, או שהקוד שונה.
  Future<bool> applyGuestStates(List<dynamic> states) async {
    var changed = false;
    final f = guestFlags;
    for (final s in states.cast<Map<String, dynamic>>()) {
      final p = players.where((x) => x.id == s['id']).firstOrNull;
      if (p == null) continue;
      switch (s['state']) {
        case 'approved' || 'pending':
          final ok = s['state'] == 'approved';
          final name = s['name'] as String? ?? p.name;
          if (p.approved != ok || p.name != name || f.containsKey(p.id)) changed = true;
          p.approved = ok;
          p.name = name;
          f.remove(p.id);
        case 'deleted':
          players.remove(p);
          f.remove(p.id);
          changed = true;
        case 'reset':
          p.pinHash = null;
          f[p.id] = 'reset';
          changed = true;
        case 'pin_changed':
          f[p.id] = 'changed';
          changed = true;
      }
    }
    if (changed) {
      await prefs.setString(_kGuest, jsonEncode(f));
      await _save(notify: false);
    }
    return changed;
  }

  /// הקוד החדש שהמנהל קבע, אחרי שהשרת אישר שהוא נכון.
  Future<void> adoptPinHash(Player p, String hash) async {
    p.pinHash = hash;
    await _save(notify: false);
  }

  static Future<PinStore> open() async {
    final s = PinStore._(await SharedPreferences.getInstance());
    s._loadAdmin();
    final raw = s.prefs.getString(_kPlayers);
    if (raw != null) {
      s.players = (jsonDecode(raw) as List).map((e) => Player.fromJson(e as Map<String, dynamic>)).toList();
    }
    try {
      s.tombstones = (jsonDecode(s.prefs.getString(_kTomb) ?? '{}') as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {}
    return s;
  }

  Future<void> _save({bool notify = true}) async {
    await prefs.setString(_kPlayers, jsonEncode(players.map((p) => p.toJson()).toList()));
    await prefs.setString(_kTomb, jsonEncode(tombstones));
    if (notify) onChanged?.call();
  }

  // ---------------- סנכרון ----------------

  /// מה שולחים לענן: כל התלמידים + המחיקות.
  List<Map<String, dynamic>> syncPayload() => [
        for (final p in players) {...p.toJson(), 'deleted': false},
        for (final e in tombstones.entries) {'id': e.key, 'name': '', 'color': 0, 'deleted': true, 'updatedAt': e.value},
      ];

  Map<String, dynamic>? adminPayload() {
    final h = prefs.getString(_kAdmin);
    return h == null || h == retiredAdminHash ? null : {'hash': h, 'updatedAt': prefs.getInt(_kAdminTs) ?? 0};
  }

  /// ממזג את מה שבענן: השינוי האחרון מנצח. מחזיר true אם משהו השתנה במכשיר.
  Future<bool> mergeRemote(List<dynamic> remote, Map<String, dynamic>? admin) async {
    var changed = false;
    for (final r in remote.cast<Map<String, dynamic>>()) {
      final id = r['id'] as String;
      final ts = (r['updatedAt'] as num?)?.toInt() ?? 0;
      final local = players.where((p) => p.id == id).firstOrNull;
      final localTs = local?.updatedAt ?? tombstones[id] ?? -1;
      if (ts <= localTs) {
        final re = (r['entries'] as num?)?.toInt() ?? 0;
        if (local != null && re > local.entries) {
          local.entries = re;
          changed = true;
        }
        continue;
      }
      changed = true;
      if (r['deleted'] == true) {
        players.removeWhere((p) => p.id == id);
        tombstones[id] = ts;
      } else {
        tombstones.remove(id);
        final p = Player.fromJson(r);
        if (local == null) {
          players.add(p);
        } else {
          p.entries = math.max(p.entries, local.entries);
          players[players.indexOf(local)] = p;
        }
      }
    }
    if (admin != null && admin['hash'] is String && admin['hash'] != retiredAdminHash) {
      final ts = (admin['updatedAt'] as num?)?.toInt() ?? 0;
      if (ts > (prefs.getInt(_kAdminTs) ?? -1)) {
        await prefs.setString(_kAdmin, admin['hash'] as String);
        await prefs.setInt(_kAdminTs, ts);
        _loadAdmin();
        changed = true;
      }
    }
    if (changed) await _save(notify: false);
    return changed;
  }

  /// כמה פעמים נפתחה האפליקציה במכשיר.
  int get appOpens => prefs.getInt(_kOpens) ?? 0;
  Future<void> countAppOpen() => prefs.setInt(_kOpens, appOpens + 1);
  int get totalEntries => players.fold(0, (a, p) => a + p.entries);

  Future<void> countEntry(Player p) async {
    p.entries++;
    _touch(p);
    await _save();
  }

  /// [approved]: שחקן שהמנהל הוסיף — מאושר מיד. שחקן שנרשם לבד — מחכה לאישור.
  Future<Player> addPlayer(String name, int color, {bool approved = true}) async {
    final p = Player(id: DateTime.now().microsecondsSinceEpoch.toString(), name: name, color: color, approved: approved, updatedAt: _now);
    players.add(p);
    await _save();
    return p;
  }

  Future<void> setPin(Player p, String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('קוד חייב להיות 4 ספרות');
    p.pinHash = hashPin(p.id, pin);
    _touch(p);
    await _save();
  }

  Future<void> approve(Player p, {bool value = true}) async {
    p.approved = value;
    _touch(p);
    await _save();
  }

  Future<void> rename(Player p, String name) async {
    p.name = name;
    _touch(p);
    await _save();
  }

  Future<void> resetPin(Player p) async {
    p.pinHash = null;
    _touch(p);
    await _save();
  }

  Future<void> removePlayer(Player p) async {
    players.removeWhere((x) => x.id == p.id);
    tombstones[p.id] = _now;
    await _save();
  }

  Future<void> setAdminPin(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('קוד חייב להיות 4 ספרות');
    if (isRetiredAdminPin(pin)) throw ArgumentError('הקוד הישן בוטל');
    final h = hashPin('admin', pin);
    await prefs.setString(_kAdmin, h);
    await prefs.setInt(_kAdminTs, _now);
    _loadAdmin();
    onChanged?.call();
  }
}
