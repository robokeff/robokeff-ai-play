import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

/// תו במנגינה. תדר 0 = הפסקה.
class MelodyNote {
  final int frequency;
  final double beats;
  final String label;
  const MelodyNote(this.frequency, this.beats, this.label);
  bool get isRest => frequency == 0;
  Map<String, dynamic> toJson() => {'frequency': frequency, 'beats': beats, 'label': label};
}

/// מנגינה בפורמט של האתר (robokeff-melody, schema 1).
class Melody {
  static const storageKey = 'robokeff-melodies-v1';
  static const maxItems = 100;
  static const noteNames = ['דו', 'דו♯', 'רה', 'רה♯', 'מי', 'פה', 'פה♯', 'סול', 'סול♯', 'לה', 'לה♯', 'סי'];

  final String name;
  final int bpm;
  final List<MelodyNote> notes;
  final String? id, icon, category, credit;

  const Melody({required this.name, required this.bpm, required this.notes, this.id, this.icon, this.category, this.credit});

  /// תדר של תו (כמו באתר): 440Hz ב-A4.
  static int noteFrequency(int semitone, int octave) => (440 * math.pow(2, ((octave + 1) * 12 + semitone - 69) / 12)).round();
  static String noteLabel(int semitone, int octave) => '${noteNames[semitone]} $octave';

  double secondsOf(MelodyNote n) => n.beats * 60 / bpm;
  double get totalSeconds => notes.fold(0.0, (a, n) => a + secondsOf(n));

  /// אותן בדיקות כמו באתר. מחזיר הודעת שגיאה בעברית או null.
  String? validate() {
    if (notes.isEmpty || notes.length > 128) return 'מנגינה צריכה 1–128 תווים';
    if (bpm < 40 || bpm > 240) return 'קצב המנגינה חייב להיות 40–240 פעימות בדקה';
    for (final n in notes) {
      if (n.frequency != 0 && (n.frequency < 100 || n.frequency > 4000)) return 'תדר לא תקין: 100–4000Hz או הפסקה';
      if (n.beats < 0.25 || n.beats > 4) return 'אורך תו: 0.25–4 פעימות';
    }
    if (totalSeconds > 300) return 'המנגינה ארוכה מדי: עד 5 דקות';
    return null;
  }

  Melody copyWith({String? name, int? bpm, List<MelodyNote>? notes}) =>
      Melody(name: name ?? this.name, bpm: bpm ?? this.bpm, notes: notes ?? this.notes);

  Map<String, dynamic> toJson() => {'type': 'robokeff-melody', 'schema': 1, 'name': name, 'bpm': bpm, 'notes': notes.map((n) => n.toJson()).toList()};

  static Melody fromJson(Map<String, dynamic> j) {
    if (j['type'] != 'robokeff-melody' || j['schema'] != 1 || j['notes'] is! List) throw const FormatException('נדרש קובץ מנגינה Robokeff');
    final m = Melody(
      name: (j['name']?.toString().trim().isNotEmpty ?? false) ? j['name'].toString().trim() : 'המנגינה שלי',
      bpm: (j['bpm'] as num).round(),
      notes: (j['notes'] as List).map((e) {
        final n = e as Map<String, dynamic>;
        return MelodyNote((n['frequency'] as num).round(), (n['beats'] as num).toDouble(), n['label']?.toString() ?? '${n['frequency']}Hz');
      }).toList(),
    );
    final err = m.validate();
    if (err != null) throw FormatException(err);
    return m;
  }

  static List<Melody> decodeLibrary(String? s) {
    if (s == null) return [];
    try {
      return (jsonDecode(s) as List).take(maxItems).map((e) => fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  static String encodeLibrary(List<Melody> l) => jsonEncode(l.map((m) => m.toJson()).toList());

  /// שורות Python לבקר — כמו האתר: תו = SetInSound(תדר, מילישניות), הפסקה = המתנה.
  List<String> pythonLines() => [
        for (final n in notes)
          n.isRest
              ? 'rcu.SetWaitForTime(${_trim(secondsOf(n))})'
              : 'rcu.SetInSound(${n.frequency}, ${(secondsOf(n) * 1000).round()})',
      ];

  static String _trim(double s) {
    final r = double.parse(s.toStringAsFixed(4));
    return r % 1 == 0 ? r.toInt().toString() : r.toString();
  }

  /// קובץ WAV לנגינה בטלפון (גל סינוס עם דעיכה קצרה), בלי קבצי שמע חיצוניים.
  Uint8List toWav({int sampleRate = 22050}) {
    final samples = <int>[];
    for (final n in notes) {
      final len = (secondsOf(n) * sampleRate).round();
      final fade = math.min(len ~/ 8, (0.02 * sampleRate).round());
      for (var i = 0; i < len; i++) {
        if (n.isRest) {
          samples.add(0);
          continue;
        }
        var env = 1.0;
        if (i < fade) env = i / fade;
        if (i > len - fade) env = (len - i) / fade;
        samples.add((math.sin(2 * math.pi * n.frequency * i / sampleRate) * 0.45 * env * 32767).round());
      }
    }
    final data = ByteData(44 + samples.length * 2);
    void str(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    data.setUint32(4, 36 + samples.length * 2, Endian.little);
    str(8, 'WAVE');
    str(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    str(36, 'data');
    data.setUint32(40, samples.length * 2, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      data.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return data.buffer.asUint8List();
  }

  /// מנגינות לדוגמה — מהאתר (עיבודים לימודיים, בלי הקלטות ובלי מילים).
  static const presets = <Melody>[
  Melody(name: 'נצנץ כוכב קטן', bpm: 110, id: 'twinkle', icon: '⭐', category: 'ילדים', credit: 'לחן עממי · עיבוד לימודי לבקר', notes: [MelodyNote(523, 1, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 2, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 2, 'רה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 2, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 2, 'דו 5')]),
  Melody(name: 'אחינו יעקב', bpm: 112, id: 'jacques', icon: '🔔', category: 'ילדים', credit: 'לחן מסורתי · Frère Jacques', notes: [MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(880, 0.5, 'לה 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(698, 0.5, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(880, 0.5, 'לה 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(698, 0.5, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(392, 1, 'סול 4'), MelodyNote(523, 2, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(392, 1, 'סול 4'), MelodyNote(523, 2, 'דו 5')]),
  Melody(name: 'מרי והכבש', bpm: 116, id: 'mary', icon: '🐑', category: 'ילדים', credit: 'לחן מסורתי · עיבוד קצר לבקר', notes: [MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 2, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(587, 2, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 2, 'דו 5')]),
  Melody(name: 'גשר לונדון', bpm: 120, id: 'london', icon: '🌉', category: 'ילדים', credit: 'לחן עממי · עיבוד קצר לבקר', notes: [MelodyNote(784, 1.5, 'סול 5'), MelodyNote(880, 0.5, 'לה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 2, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(784, 1.5, 'סול 5'), MelodyNote(880, 0.5, 'לה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(587, 2, 'רה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(523, 2, 'דו 5')]),
  Melody(name: 'אודה לשמחה', bpm: 116, id: 'joy', icon: '🌈', category: 'ילדים', credit: 'בטהובן · מנגינת הנושא בעיבוד לימודי', notes: [MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1.5, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(587, 2, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1.5, 'רה 5'), MelodyNote(523, 0.5, 'דו 5'), MelodyNote(523, 2, 'דו 5')]),
  Melody(name: 'חתור בסירה', bpm: 108, id: 'row', icon: '🚣', category: 'ילדים', credit: 'לחן מסורתי · עיבוד קצר לבקר', notes: [MelodyNote(523, 1.5, 'דו 5'), MelodyNote(523, 1.5, 'דו 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(659, 1.5, 'מי 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 0.5, 'פה 5'), MelodyNote(784, 3, 'סול 5'), MelodyNote(1047, 0.5, 'דו 6'), MelodyNote(1047, 0.5, 'דו 6'), MelodyNote(1047, 0.5, 'דו 6'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(523, 0.5, 'דו 5'), MelodyNote(523, 0.5, 'דו 5'), MelodyNote(523, 0.5, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 0.5, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(523, 3, 'דו 5')]),
  Melody(name: 'מעוז צור · פתיחה', bpm: 105, id: 'maoz', icon: '🕎', category: 'חגים', credit: 'חנוכה · לחן אשכנזי מסורתי, פתיחה בעיבוד קצר', notes: [MelodyNote(523, 1, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(523, 2, 'דו 5'), MelodyNote(0, 0.5, 'הפסקה'), MelodyNote(523, 1, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(523, 2, 'דו 5')]),
  Melody(name: 'ריקוד הרובוטים לפורים', bpm: 150, id: 'purim', icon: '🎭', category: 'חגים', credit: 'מנגינה מקורית של Robokeff לפורים', notes: [MelodyNote(587, 0.5, 'רה 5'), MelodyNote(698, 0.5, 'פה 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(880, 0.5, 'לה 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(880, 2, 'לה 5'), MelodyNote(0, 0.5, 'הפסקה'), MelodyNote(587, 0.5, 'רה 5'), MelodyNote(698, 0.5, 'פה 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(1047, 0.5, 'דו 6'), MelodyNote(880, 0.5, 'לה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(698, 0.5, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 2, 'רה 5')]),
  Melody(name: 'אביב של רובוטים', bpm: 100, id: 'spring', icon: '🌸', category: 'חגים', credit: 'מנגינה מקורית של Robokeff לפסח ולאביב', notes: [MelodyNote(523, 1, 'דו 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(659, 2, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 1, 'דו 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(0, 0.5, 'הפסקה'), MelodyNote(659, 1, 'מי 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(1047, 2, 'דו 6'), MelodyNote(988, 1, 'סי 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 2, 'דו 5')]),
  Melody(name: 'שנה טובה לרובוט', bpm: 104, id: 'new-year', icon: '🍎', category: 'חגים', credit: 'מנגינה מקורית של Robokeff לראש השנה', notes: [MelodyNote(523, 0.5, 'דו 5'), MelodyNote(523, 0.5, 'דו 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(659, 0.5, 'מי 5'), MelodyNote(784, 0.5, 'סול 5'), MelodyNote(1047, 2, 'דו 6'), MelodyNote(0, 0.5, 'הפסקה'), MelodyNote(880, 1, 'לה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 2, 'רה 5'), MelodyNote(784, 2, 'סול 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(698, 1, 'פה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(880, 1, 'לה 5'), MelodyNote(784, 1, 'סול 5'), MelodyNote(659, 1, 'מי 5'), MelodyNote(587, 1, 'רה 5'), MelodyNote(523, 2, 'דו 5')]),  ];
}
