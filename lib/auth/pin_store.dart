import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// פרופיל ילד. הקוד נשמר רק כ-hash עם salt, לא כטקסט.
class Player {
  final String id;
  String name;
  int color;
  String? pinHash; // null = יבחר קוד חדש בכניסה הבאה
  Player({required this.id, required this.name, required this.color, this.pinHash});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color, 'pinHash': pinHash};
  factory Player.fromJson(Map<String, dynamic> j) =>
      Player(id: j['id'] as String, name: j['name'] as String, color: j['color'] as int, pinHash: j['pinHash'] as String?);
}

enum PinResult { ok, wrong, locked, admin, needsNewPin }

String hashPin(String salt, String pin) => sha256.convert(utf8.encode('robokeff:$salt:$pin')).toString();

bool isValidPin(String pin) => RegExp(r'^\d{4}$').hasMatch(pin);

/// לוגיקת קודים — טהורה, בלי אחסון, כדי שאפשר לבדוק אותה.
class PinLogic {
  static const maxTries = 5;
  static const lockDuration = Duration(minutes: 1);
  final String adminHash;
  final Map<String, int> _fails = {};
  final Map<String, DateTime> _lockedUntil = {};
  PinLogic(this.adminHash);

  bool isAdmin(String pin) => hashPin('admin', pin) == adminHash;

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
      return PinResult.ok;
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
  /// קוד המנהל ההתחלתי הוא 9985 (נשמר כ-hash). מומלץ לשנות במסך הניהול.
  static final defaultAdminHash = hashPin('admin', '9985');
  static const _kPlayers = 'players_v1', _kAdmin = 'admin_hash_v1';

  final SharedPreferences prefs;
  late PinLogic logic;
  List<Player> players = [];
  PinStore._(this.prefs);

  static Future<PinStore> open() async {
    final s = PinStore._(await SharedPreferences.getInstance());
    s.logic = PinLogic(s.prefs.getString(_kAdmin) ?? defaultAdminHash);
    final raw = s.prefs.getString(_kPlayers);
    if (raw != null) {
      s.players = (jsonDecode(raw) as List).map((e) => Player.fromJson(e as Map<String, dynamic>)).toList();
    }
    return s;
  }

  Future<void> _save() => prefs.setString(_kPlayers, jsonEncode(players.map((p) => p.toJson()).toList()));

  Future<Player> addPlayer(String name, int color) async {
    final p = Player(id: DateTime.now().microsecondsSinceEpoch.toString(), name: name, color: color);
    players.add(p);
    await _save();
    return p;
  }

  Future<void> setPin(Player p, String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('קוד חייב להיות 4 ספרות');
    p.pinHash = hashPin(p.id, pin);
    await _save();
  }

  Future<void> resetPin(Player p) async {
    p.pinHash = null;
    await _save();
  }

  Future<void> removePlayer(Player p) async {
    players.removeWhere((x) => x.id == p.id);
    await _save();
  }

  Future<void> setAdminPin(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('קוד חייב להיות 4 ספרות');
    final h = hashPin('admin', pin);
    await prefs.setString(_kAdmin, h);
    logic = PinLogic(h);
  }
}
