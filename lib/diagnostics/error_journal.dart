import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// תקלה אחת ביומן — מקובצת לפי "חתימה" (אותה תקלה בלי מספרים/זמנים), עם מונה.
class ErrorEntry {
  final String key; // חתימה לקיבוץ
  final String category; // bluetooth / motion / camera / app / voice …
  String message; // הדוגמה האחרונה
  int count;
  DateTime first, last;
  String version;
  bool sent; // נשלחה לשיפור

  ErrorEntry(this.key, this.category, this.message, this.count, this.first, this.last, this.version, {this.sent = false});

  bool get recurring => count >= 3;

  Map<String, dynamic> toJson() => {
        'k': key,
        'c': category,
        'm': message,
        'n': count,
        'f': first.toIso8601String(),
        'l': last.toIso8601String(),
        'v': version,
        's': sent,
      };
  static ErrorEntry fromJson(Map<String, dynamic> j) => ErrorEntry(
        j['k'] as String,
        j['c'] as String? ?? 'app',
        j['m'] as String? ?? '',
        (j['n'] as num?)?.toInt() ?? 1,
        DateTime.tryParse(j['f'] as String? ?? '') ?? DateTime.now(),
        DateTime.tryParse(j['l'] as String? ?? '') ?? DateTime.now(),
        j['v'] as String? ?? '',
        sent: j['s'] as bool? ?? false,
      );
}

/// יומן תקלות קבוע (נשמר בטלפון): מקבץ תקלות זהות, סופר כמה פעמים חזרו,
/// ומפיק דוח מסודר לשליחה לשיפור. בלי פרטים אישיים — רק טקסט התקלה, גרסה וזמן.
class ErrorJournal {
  static const _key = 'error_journal_v1';
  static const maxEntries = 60;
  static SharedPreferences? _prefs;
  static String version = '';
  static final List<ErrorEntry> entries = [];

  /// נקרא כשתקלה חוזרת על עצמה (3 פעמים ומעלה) — לשליחה אוטומטית לשיפור.
  static void Function(ErrorEntry e)? onRecurring;

  static void init(SharedPreferences p, String appVersion) {
    _prefs = p;
    version = appVersion;
    entries.clear();
    try {
      final raw = p.getString(_key);
      if (raw != null) entries.addAll((jsonDecode(raw) as List).map((e) => ErrorEntry.fromJson(e as Map<String, dynamic>)));
    } catch (_) {}
  }

  /// חתימה: בלי מספרים, כתובות ומזהים — כדי ש"Timed out after 10s" ו-"after 8s" ייספרו יחד.
  static String signature(String category, String msg) {
    final s = msg
        .replaceAll(RegExp(r'[0-9A-F]{2}(:[0-9A-F]{2}){5}'), '#mac')
        .replaceAll(RegExp(r'\d+(\.\d+)?'), '#')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return '$category|${s.length > 160 ? s.substring(0, 160) : s}';
  }

  /// הקטגוריה לפי תוכן ההודעה.
  static String categorize(String msg) {
    final m = msg.toLowerCase();
    if (m.contains('gatt') || m.contains('bluetooth') || m.contains('connect') || m.contains('mtu') || msg.contains('חיבור') || msg.contains('בקר')) {
      return 'bluetooth';
    }
    if (m.contains('motor') || m.contains('motion') || m.contains('encoder')) return 'motion';
    if (m.contains('camera') || msg.contains('מצלמה')) return 'camera';
    if (m.contains('speech') || msg.contains('דיבור')) return 'voice';
    return 'app';
  }

  static void record(String msg, {String? category}) {
    final cat = category ?? categorize(msg);
    final key = signature(cat, msg);
    final now = DateTime.now();
    final e = entries.where((x) => x.key == key).firstOrNull;
    if (e != null) {
      e.count++;
      e.last = now;
      e.message = msg.length > 400 ? msg.substring(0, 400) : msg;
      e.version = version;
      if (e.count == 3) onRecurring?.call(e); // נהייתה תקלה חוזרת
    } else {
      entries.add(ErrorEntry(key, cat, msg.length > 400 ? msg.substring(0, 400) : msg, 1, now, now, version));
      if (entries.length > maxEntries) {
        entries.sort((a, b) => a.last.compareTo(b.last));
        entries.removeAt(0);
      }
    }
    _save();
  }

  static void _save() {
    try {
      _prefs?.setString(_key, jsonEncode(entries.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  static void markSent(Iterable<ErrorEntry> es) {
    for (final e in es) {
      e.sent = true;
    }
    _save();
  }

  static void clear() {
    entries.clear();
    _save();
  }

  static List<ErrorEntry> sorted() => [...entries]..sort((a, b) => b.count != a.count ? b.count.compareTo(a.count) : b.last.compareTo(a.last));

  static const categoryNames = {'bluetooth': 'בלוטוס', 'motion': 'תנועה', 'camera': 'מצלמה', 'voice': 'קול', 'app': 'אפליקציה'};

  /// דוח טקסט מסודר — לשליחה לשיפור (וואטסאפ / העתקה).
  static String report({Iterable<ErrorEntry>? only, String extra = ''}) {
    final list = only?.toList() ?? sorted();
    final b = StringBuffer('Aikeff — דוח תקלות · גרסה $version · ${DateTime.now().toIso8601String().substring(0, 16)}\n');
    if (extra.isNotEmpty) b.writeln(extra);
    for (final e in list) {
      b.writeln('');
      b.writeln('[${categoryNames[e.category] ?? e.category}] ×${e.count}${e.recurring ? ' (חוזרת)' : ''} · אחרונה ${e.last.toIso8601String().substring(5, 16)}');
      b.writeln(e.message);
    }
    return b.toString();
  }
}
