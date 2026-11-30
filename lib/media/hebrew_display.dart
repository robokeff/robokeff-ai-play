import 'led_drawing.dart';

/// אותיות עבריות, ספרות וסימנים למסך הלד של הבקר (7×5) — הגופן של האתר "מתכנתים בכיף".
/// כל אות היא 5×5 נקודות, ממורכזת על 7 העמודות.
class HebrewDisplay {
  static const maxChars = 40;
  static const _glyphs = <String, List<String>>{
  'א': ['10010', '01010', '00100', '01010', '10001'],
  'ב': ['11110', '00010', '00010', '00010', '11111'],
  'ג': ['00110', '00010', '00010', '00110', '01010'],
  'ד': ['11111', '00010', '00010', '00010', '00010'],
  'ה': ['11111', '00001', '10001', '10001', '10001'],
  'ו': ['00110', '00010', '00010', '00010', '00010'],
  'ז': ['01111', '00100', '00100', '00100', '00100'],
  'ח': ['11111', '10001', '10001', '10001', '10001'],
  'ט': ['10011', '10101', '10001', '10001', '11111'],
  'י': ['00110', '00010', '00000', '00000', '00000'],
  'כ': ['11110', '00010', '00010', '00010', '11110'],
  'ך': ['11110', '00010', '00010', '00010', '00010'],
  'ל': ['10000', '10000', '11110', '00010', '00100'],
  'מ': ['01110', '11001', '10001', '10001', '10001'],
  'ם': ['11111', '10001', '10001', '10001', '11111'],
  'נ': ['00110', '00010', '00010', '00010', '01110'],
  'ן': ['00110', '00010', '00010', '00010', '00010'],
  'ס': ['01110', '10001', '10001', '10001', '01110'],
  'ע': ['10010', '10010', '10010', '01010', '11110'],
  'פ': ['11111', '10001', '11101', '00001', '11111'],
  'ף': ['11111', '10001', '11101', '00001', '00001'],
  'צ': ['10010', '01010', '00100', '00010', '11111'],
  'ץ': ['10010', '01010', '00100', '00100', '00100'],
  'ק': ['11111', '00001', '10001', '10010', '10000'],
  'ר': ['11110', '00010', '00010', '00010', '00010'],
  'ש': ['10101', '10101', '10101', '10101', '11111'],
  'ת': ['11110', '01010', '01010', '01010', '11010'],
  '0': ['01110', '10001', '10001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '01110'],
  '2': ['11110', '00001', '01110', '10000', '11111'],
  '3': ['11110', '00001', '01110', '00001', '11110'],
  '4': ['10010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '11110'],
  '6': ['01111', '10000', '11110', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '00100'],
  '8': ['01110', '10001', '01110', '10001', '01110'],
  '9': ['01110', '10001', '01111', '00001', '11110'],
  ' ': ['00000', '00000', '00000', '00000', '00000'],
  '.': ['00000', '00000', '00000', '00000', '00100'],
  ',': ['00000', '00000', '00000', '00100', '01000'],
  '!': ['00100', '00100', '00100', '00000', '00100'],
  '?': ['01110', '00010', '00100', '00000', '00100'],
  ':': ['00000', '00100', '00000', '00100', '00000'],
  '-': ['00000', '00000', '01110', '00000', '00000'],
  };

  static bool supports(String ch) => _glyphs.containsKey(ch);

  /// הסרת ניקוד וטעמים, כמו באתר.
  static String clean(String t) => t.replaceAll(RegExp('[\u0591-\u05BD\u05BF-\u05C7]'), '');

  static bool hasHebrew(String t) => RegExp('[\u05D0-\u05EA]').hasMatch(t);

  /// אות → 35 נקודות.
  static List<bool> glyph(String ch) {
    final rows = _glyphs[ch];
    if (rows == null) throw FormatException('התו „$ch” אינו נתמך בתצוגת העברית.');
    return [for (final r in rows) ...('0${r}0').split('').map((c) => c == '1')];
  }

  /// מחזיר הודעת שגיאה, או null אם אפשר להציג.
  static String? validate(String text) {
    final t = clean(text);
    if (t.trim().isEmpty || t.runes.length > maxChars) return 'הזינו עד 40 אותיות עבריות, ספרות, רווחים או סימני פיסוק פשוטים.';
    for (final r in t.runes) {
      final ch = String.fromCharCode(r);
      if (!supports(ch)) return 'התו „$ch” אינו נתמך בתצוגת העברית.';
    }
    return null;
  }

  /// אות אחר אות, לפי סדר הקריאה.
  static List<List<bool>> letters(String text) => [for (final r in clean(text).runes) glyph(String.fromCharCode(r))];

  /// מילה שנעה על המסך (כמו scrollHebrewFrames באתר).
  static List<List<bool>> scroll(String text) {
    final ls = letters(text);
    final width = ls.length * 8;
    final rows = List.generate(5, (_) => <bool>[]);
    for (final g in ls.reversed) {
      for (var y = 0; y < 5; y++) {
        rows[y].addAll(g.sublist(y * 7, y * 7 + 7));
        rows[y].add(false);
      }
    }
    return [
      for (var step = 0; step <= width + 7; step++)
        List.generate(35, (i) {
          final x = i % 7 - (-width + step);
          final row = rows[i ~/ 7];
          return x >= 0 && x < row.length && row[x];
        }),
    ];
  }

  static String _sec(double s) {
    final v = double.parse(s.clamp(0.05, 60).toStringAsFixed(2));
    return v % 1 == 0 ? v.toInt().toString() : v.toString();
  }

  /// שורות Python לבקר: כל מסגרת = SetDisplayPatternTime(hex, שניות). [scrolling] = מילה נעה.
  static List<String> pythonLines(String text, {bool scrolling = false, double seconds = 0.5}) => [
        for (final f in scrolling ? scroll(text) : letters(text)) 'rcu.SetDisplayPatternTime("${LedDrawing('t', f).hex}", ${_sec(seconds)})',
      ];

  /// טקסט באנגלית — הפקודה של הבקר עצמו.
  static String englishLine(String text) => 'rcu.SetDisplayStr("${text.replaceAll(RegExp(r'[^A-Za-z0-9 !?.:,-]'), '')}")';

  /// עברית → אותיות לד; אנגלית → SetDisplayStr.
  static List<String> autoLines(String text, {bool scrolling = false, double seconds = 0.5}) =>
      hasHebrew(text) ? pythonLines(text, scrolling: scrolling, seconds: seconds) : [englishLine(text)];
}
