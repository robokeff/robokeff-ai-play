import 'dart:convert';

/// ציור למסך הלד של הבקר: 7 עמודות × 5 שורות = 35 נקודות, לפי השורות.
/// אותו פורמט כמו באתר (robokeff-led-drawing, schema 1).
class LedDrawing {
  static const width = 7, height = 5, count = 35;
  static const storageKey = 'robokeff-led-gallery-v1';
  static const maxItems = 100;

  final String name;
  final List<bool> pixels;
  LedDrawing(String name, List<bool> pixels)
      : name = _cleanName(name),
        pixels = List.unmodifiable(_check(pixels));

  static String _cleanName(String n) {
    final t = n.trim();
    return t.isEmpty ? 'ציור לד' : (t.length > 80 ? t.substring(0, 80) : t);
  }

  static List<bool> _check(List<bool> p) {
    if (p.length != count) throw const FormatException('נדרש ציור של 7 עמודות × 5 שורות, 35 נקודות');
    return [...p];
  }

  static LedDrawing fromRows(String name, String rows) =>
      LedDrawing(name, rows.replaceAll('/', '').split('').map((c) => c == '1').toList());

  bool at(int x, int y) => pixels[y * width + x];

  /// קידוד לבקר — זהה ל-patternHex באתר: כל שורה → בייט (הנקודה השמאלית = הביט הנמוך).
  String get hex => List.generate(height, (y) {
        final bits = pixels.sublist(y * width, y * width + width).reversed.map((b) => b ? '1' : '0').join();
        return int.parse(bits, radix: 2).toRadixString(16).padLeft(2, '0');
      }).join();

  LedDrawing flipped({required bool horizontal}) => LedDrawing(
        name,
        List.generate(count, (i) {
          final x = i % width, y = i ~/ width;
          return pixels[(horizontal ? y : height - 1 - y) * width + (horizontal ? width - 1 - x : x)];
        }),
      );

  LedDrawing inverted() => LedDrawing(name, pixels.map((p) => !p).toList());
  LedDrawing renamed(String n) => LedDrawing(n, pixels);

  Map<String, dynamic> toJson() => {'type': 'robokeff-led-drawing', 'schema': 1, 'width': width, 'height': height, 'name': name, 'pixels': pixels};

  /// קריאה מקובץ/טקסט, עם אותן בדיקות כמו באתר.
  static LedDrawing fromJson(Map<String, dynamic> j) {
    final px = j['pixels'];
    if (j['type'] != 'robokeff-led-drawing' || j['schema'] != 1 || j['width'] != width || j['height'] != height || px is! List || px.length != count || px.any((x) => x is! bool)) {
      throw const FormatException('נדרש קובץ ציור Robokeff תקין: 7 עמודות × 5 שורות, 35 נקודות');
    }
    return LedDrawing(j['name']?.toString() ?? 'ציור לד', px.cast<bool>());
  }

  static List<LedDrawing> decodeLibrary(String? s) {
    if (s == null) return [];
    try {
      final a = jsonDecode(s) as List;
      return a.take(maxItems).map((e) => fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  static String encodeLibrary(List<LedDrawing> l) => jsonEncode(l.map((d) => d.toJson()).toList());

  /// פקודת הבקר: ציור לזמן מוגבל (0.1–60 שניות).
  String python(double seconds) => 'rcu.SetDisplayPatternTime("$hex", ${_sec(seconds)})';

  static String _sec(double s) {
    final v = s.clamp(0.1, 60).toDouble();
    return v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(1);
  }

  /// רעיונות להתחלה — מהאתר.
  static final presets = [
    fromRows('חיוך', '0000000/0100010/0000000/0100010/0011100'),
    fromRows('לב', '0110110/1111111/1111111/0111110/0011100'),
    fromRows('חץ ימינה', '0001000/0000100/1111110/0000100/0001000'),
    fromRows('כוכב', '0001000/1011101/0111110/0011100/0100010'),
    fromRows('בית', '0001000/0011100/0111110/0100010/0111110'),
    fromRows('וי', '0000001/0000010/1000100/0101000/0010000'),
  ];
}
