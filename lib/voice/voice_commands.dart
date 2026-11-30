import 'dart:convert';

import '../game_engine/actions.dart';

/// מה זוהה מתוך משפט שנאמר.
enum VoiceKind { stop, action, led, melody, text, sequence }

class VoiceCommand {
  final VoiceKind kind;
  final RobotAction? action;
  final int times;
  final int led;
  final String text;
  final String heard;
  final List<RobotAction> actions; // פקודה משלכם: רצף פעולות
  const VoiceCommand(this.kind, {this.action, this.times = 1, this.led = 0, this.text = '', this.heard = '', this.actions = const []});

  String get label => switch (kind) {
        VoiceKind.stop => '■ עצור',
        VoiceKind.action => '${actionInfo[action]!.emoji} ${actionInfo[action]!.name}${times > 1 ? ' × $times' : ''}',
        VoiceKind.led => '💡 נורה: ${VoiceParser.ledWords.entries.firstWhere((e) => e.value == led, orElse: () => const MapEntry('?', 0)).key}',
        VoiceKind.melody => '🎵 מנגינה',
        VoiceKind.text => '🔤 "$text"',
        VoiceKind.sequence => '🧩 ${text.isEmpty ? '' : '"$text": '}${actions.map((a) => actionInfo[a]!.emoji).join(' ')}',
      };
}

/// הגדרות מתקדמות לזיהוי קולי.
class VoiceSettings {
  String lang; // 'he' או 'en'
  bool wakeWord; // צריך לומר קודם "רובוט"
  String wake;
  bool continuous; // ממשיך להקשיב אחרי כל פקודה
  bool numbers; // "קדימה 3 פעמים"
  bool speakBack; // להציג על מסך הבקר מה שמעתי
  Map<String, List<String>> extra; // מילים משלכם לכל פקודה (שם הפעולה → מילים)
  List<CustomVoiceCommand> custom; // משפט משלכם → רצף פעולות

  VoiceSettings({List<CustomVoiceCommand>? custom, this.lang = 'he', this.wakeWord = false, this.wake = 'רובוט', this.continuous = true, this.numbers = true, this.speakBack = false, Map<String, List<String>>? extra})
      : extra = extra ?? {},
        custom = custom ?? [];

  Map<String, dynamic> toJson() => {'lang': lang, 'wakeWord': wakeWord, 'wake': wake, 'continuous': continuous, 'numbers': numbers, 'speakBack': speakBack, 'extra': extra, 'custom': custom.map((c) => c.toJson()).toList()};
  static VoiceSettings fromJson(Map<String, dynamic> j) => VoiceSettings(
        lang: j['lang'] == 'en' ? 'en' : 'he',
        wakeWord: j['wakeWord'] as bool? ?? false,
        wake: (j['wake'] as String?)?.trim().isNotEmpty == true ? (j['wake'] as String).trim() : 'רובוט',
        continuous: j['continuous'] as bool? ?? true,
        numbers: j['numbers'] as bool? ?? true,
        speakBack: j['speakBack'] as bool? ?? false,
        custom: [
          for (final c in (j['custom'] as List?) ?? [])
            if (CustomVoiceCommand.fromJson(c as Map<String, dynamic>) case final x?) x,
        ],
        extra: {
          for (final e in ((j['extra'] as Map<String, dynamic>?) ?? {}).entries)
            e.key: (e.value as List).map((x) => '$x'.trim()).where((x) => x.isNotEmpty).toList(),
        },
      );
  String encode() => jsonEncode(toJson());
  static VoiceSettings decode(String? s) {
    if (s == null) return VoiceSettings();
    try {
      return fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return VoiceSettings();
    }
  }
}

/// פקודה קולית משלכם: כשאומרים [phrase] — הרובוט מבצע את [actions] לפי הסדר.
class CustomVoiceCommand {
  String phrase;
  List<RobotAction> actions;
  CustomVoiceCommand(this.phrase, this.actions);
  Map<String, dynamic> toJson() => {'p': phrase, 'a': actions.map((a) => a.name).toList()};
  static CustomVoiceCommand? fromJson(Map<String, dynamic> j) {
    final p = (j['p'] as String? ?? '').trim();
    final a = ((j['a'] as List?) ?? []).map((n) => RobotAction.values.where((x) => x.name == n).firstOrNull).whereType<RobotAction>().toList();
    if (p.isEmpty || a.isEmpty) return null;
    return CustomVoiceCommand(p, a.take(8).toList());
  }
}

/// מתרגם משפט שנאמר לפקודה. עובד בעברית ובאנגלית, סלחני לטעויות קטנות.
class VoiceParser {
  static const stopWords = ['עצור', 'עצרי', 'תעצור', 'תעצרי', 'עצירה', 'די', 'סטופ', 'stop', 'halt'];

  /// לפי סדר עדיפות: כיוונים לפני "סובב", כדי ש"תסתובב ימינה" = פנייה ימינה.
  static const nonStopWords = ['בלי הפסקה', 'בלי הגבלה', 'ללא הגבלה', 'ללא הפסקה', 'כל הזמן', 'עד שאגיד', 'non stop', 'nonstop', 'keep going'];

  static const actionWords = <RobotAction, List<String>>{
    RobotAction.armsUp: ['ידיים למעלה', 'הרם ידיים', 'hands up', 'arms up'],
    RobotAction.backward: ['אחורה', 'אחורנית', 'רוורס', 'לאחור', 'backward', 'back', 'reverse'],
    RobotAction.straightSync: ['נסיעה ישרה', 'ישר מסונכרן', 'סע ישר', 'straight'],
    RobotAction.left: ['שמאלה', 'שמאל', 'left'],
    RobotAction.right: ['ימינה', 'ימין', 'right'],
    RobotAction.forward: ['קדימה', 'קדימא', 'ישר', 'תסע', 'סע', 'נסע', 'forward', 'go'],
    RobotAction.dance: ['רקוד', 'תרקוד', 'ריקוד', 'רוקד', 'dance'],
    RobotAction.spin: ['סובב', 'תסתובב', 'סיבוב', 'הסתובב', 'spin', 'turn around'],
    RobotAction.jump: ['קפוץ', 'תקפוץ', 'קפיצה', 'jump'],
    RobotAction.wave: ['נופף', 'תנופף', 'שלום', 'hello', 'wave', 'hi'],
    RobotAction.nod: ['הנהן', 'תהנהן', 'כן', 'nod', 'yes'],
    RobotAction.beep: ['צפצף', 'תצפצף', 'צפצוף', 'ביפ', 'beep', 'honk'],
  };

  static const ledWords = <String, int>{
    'אדום': 1, 'ירוק': 2, 'כחול': 3, 'צהוב': 4, 'לבן': 7, 'תכלת': 6, 'סגול': 5,
    'red': 1, 'green': 2, 'blue': 3, 'yellow': 4, 'white': 7, 'cyan': 6, 'purple': 5,
  };
  static const ledOffWords = ['כבה', 'תכבה', 'חושך', 'כבוי', 'lights off', 'dark'];
  static const melodyWords = ['מנגינה', 'שיר', 'נגן', 'תנגן', 'מוזיקה', 'music', 'song', 'play'];
  static const textWords = ['כתוב', 'תכתוב', 'תכתבי', 'כתבי', 'write', 'show'];

  static const _numbers = <String, int>{
    'פעמיים': 2, 'אחת': 1, 'אחד': 1, 'שתיים': 2, 'שניים': 2, 'שתי': 2, 'שני': 2, 'שלוש': 3, 'שלושה': 3, 'ארבע': 4, 'ארבעה': 4,
    'חמש': 5, 'חמישה': 5, 'שש': 6, 'שישה': 6, 'שבע': 7, 'שבעה': 7, 'שמונה': 8, 'תשע': 9, 'תשעה': 9, 'עשר': 10, 'עשרה': 10,
    'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'twice': 2,
  };

  static String normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[֑-ׇ]'), '') // ניקוד
      .replaceAll(RegExp(r'[.,!?;:"״׳]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static List<String> _words(String n) => n.split(' ');

  /// מילה קצרה (עד 2 אותיות) — רק כמילה שלמה; ארוכה — גם בתוך מילה (תחיליות: ו, ת, ה…).
  static bool _has(String n, String w) {
    final x = normalize(w);
    if (x.isEmpty) return false;
    if (x.contains(' ')) return n.contains(x);
    final ws = _words(n);
    if (x.length <= 2) return ws.contains(x);
    return ws.any((t) => t == x || (t.length <= x.length + 2 && t.endsWith(x)) || t.startsWith(x));
  }

  static int countIn(String n) {
    for (final t in _words(n)) {
      final d = int.tryParse(t);
      if (d != null) return d.clamp(1, 10);
    }
    for (final e in _numbers.entries) {
      if (_words(n).contains(e.key)) return e.value;
    }
    return 1;
  }

  static VoiceCommand? parse(String heard, VoiceSettings s) {
    var n = normalize(heard);
    if (n.isEmpty) return null;
    // עצירה תמיד עובדת — גם בלי מילת ההפעלה
    if (stopWords.any((w) => _has(n, w)) || (s.extra['stop'] ?? const []).any((w) => _has(n, w))) {
      return VoiceCommand(VoiceKind.stop, heard: heard);
    }
    if (s.wakeWord) {
      final w = normalize(s.wake);
      final i = n.indexOf(w);
      if (w.isNotEmpty && i < 0) return null;
      if (w.isNotEmpty) n = n.substring(i + w.length).trim();
      if (n.isEmpty) return null;
    }
    // פקודות משלכם קודמות לכל השאר
    for (final c in s.custom) {
      final p = normalize(c.phrase);
      if (p.isNotEmpty && n.contains(p)) return VoiceCommand(VoiceKind.sequence, actions: c.actions, text: c.phrase, heard: heard);
    }
    // "כתוב שלום" → טקסט על מסך הבקר
    final ws = _words(n);
    for (var i = 0; i < ws.length; i++) {
      if (textWords.contains(ws[i]) && i + 1 < ws.length) {
        final t = ws.sublist(i + 1).join(' ');
        return VoiceCommand(VoiceKind.text, text: t.length > 40 ? t.substring(0, 40) : t, heard: heard);
      }
    }
    if (ledOffWords.any((w) => _has(n, w))) return VoiceCommand(VoiceKind.led, led: 0, heard: heard);
    for (final e in ledWords.entries) {
      if (_has(n, e.key)) return VoiceCommand(VoiceKind.led, led: e.value, heard: heard);
    }
    if (melodyWords.any((w) => _has(n, w))) return VoiceCommand(VoiceKind.melody, heard: heard);
    final times = s.numbers ? countIn(n) : 1;
    // מילים משלכם קודמות למילים הרגילות
    for (final e in s.extra.entries) {
      final a = RobotAction.values.where((x) => x.name == e.key).firstOrNull;
      if (a != null && a != RobotAction.stop && e.value.any((w) => _has(n, w))) {
        return VoiceCommand(VoiceKind.action, action: a, times: times, heard: heard);
      }
    }
    for (final e in actionWords.entries) {
      if (e.value.any((w) => _has(n, w))) {
        // "ימינה 90" / "שמאלה 45 מעלות" → פנייה מדויקת במעלות
        if (e.key == RobotAction.left || e.key == RobotAction.right) {
          final ninety = RegExp(r'\b90\b').hasMatch(n) || n.contains('תשעים');
          final fortyFive = RegExp(r'\b45\b').hasMatch(n) || n.contains('ארבעים וחמש');
          if (ninety) return VoiceCommand(VoiceKind.action, action: e.key == RobotAction.left ? RobotAction.left90 : RobotAction.right90, heard: heard);
          if (fortyFive) return VoiceCommand(VoiceKind.action, action: e.key == RobotAction.left ? RobotAction.left45 : RobotAction.right45, heard: heard);
        }
        if (nonStopWords.any((w) => n.contains(normalize(w)))) {
          if (e.key == RobotAction.forward) return VoiceCommand(VoiceKind.action, action: RobotAction.forwardNonStop, heard: heard);
          if (e.key == RobotAction.backward) return VoiceCommand(VoiceKind.action, action: RobotAction.backwardNonStop, heard: heard);
        }
        return VoiceCommand(VoiceKind.action, action: e.key, times: times, heard: heard);
      }
    }
    return null;
  }
}
