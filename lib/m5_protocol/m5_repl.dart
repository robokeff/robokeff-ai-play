import 'dart:convert';

/// פרוטוקול MicroPython raw REPL של הבקר, לפי קוד האתר "מתכנתים בכיף" (גרסה 410).
/// מקור: docs/m5_site_protocol.json. נגזר מקוד האתר — לא נבדק עדיין על בקר פיזי.
class M5Repl {
  static const ctrlA = 0x01, ctrlB = 0x02, ctrlC = 0x03, ctrlD = 0x04, cr = 0x0d;

  /// כניסה רגילה ל-raw REPL: 0d 03 · 10ms · 0d 02 · 80ms · 01 → מחכים ל-">".
  static const enterSteps = <(List<int>, int)>[
    ([cr, ctrlC], 10),
    ([cr, ctrlB], 80),
    ([ctrlA], 0),
  ];

  /// עצירת תוכנית שרצה: 03 03 · 100ms · 02 · 80ms · 01 → מחכים ל-">".
  static const interruptSteps = <(List<int>, int)>[
    ([ctrlC, ctrlC], 100),
    ([ctrlB], 80),
    ([ctrlA], 0),
  ];

  static const packetDelayMs = 8; // בין חבילות של 20 בייטים
  static const sliceDelayMs = 10; // אחרי כל פרוסה של 256 בייטים

  static List<List<int>> split(List<int> data, int size) => [
        for (var i = 0; i < data.length; i += size) data.sublist(i, i + size > data.length ? data.length : i + size),
      ];

  /// קוד → פרוסות של 256 בייטים, כל אחת מחולקת לחבילות של עד 20 בייטים.
  static List<List<List<int>>> encode(String code) =>
      split(ascii.encode(code), 256).map((s) => split(s, 20)).toList();

  // ---------- תוכניות ----------

  /// מנועים לזמן מוגבל. try/finally: גם אם עוצרים באמצע (Ctrl-C) או שהחיבור נקטע,
  /// הבקר עצמו עוצר את המנועים בסוף הזמן. (ממתין לאימות על בקר פיזי)
  static String timedMotors(int m1, int m2, double seconds) {
    final s = seconds.toStringAsFixed(2);
    return 'import rcu\n'
        'import motor\n'
        'try:\n'
        '    motor.SetMotor(1, $m1)\n'
        '    motor.SetMotor(2, $m2)\n'
        '    rcu.SetWaitForTime($s)\n'
        'finally:\n'
        '    motor.SetMotorStop(1)\n'
        '    motor.SetMotorStop(2)\n';
  }

  /// עצירה מלאה — אותן קריאות שהאתר משתמש בהן.
  static const stopAll = 'import rcu\n'
      'import motor\n'
      'try:\n'
      '    motor.SetMotorStop(1)\n'
      '    motor.SetMotorStop(2)\n'
      'finally:\n'
      '    rcu.SetRcuStop()\n';

  /// נורת LED במודול P1: 0 כבוי, 1 אדום, 2 ירוק, 3 כחול (כמו בבלוקים של האתר).
  static String led(int code) => 'import sensor\nsensor.SetFullColorLed(1, $code)\n';

  static int ledCode(int r, int g, int b) {
    if (r < 40 && g < 40 && b < 40) return 0;
    if (r >= g && r >= b) return 1;
    if (g >= r && g >= b) return 2;
    return 3;
  }

  static String tone(int hz, int ms) => 'import rcu\nrcu.SetInSound($hz, $ms)\n';
  static String melody(int n) => 'import rcu\nrcu.SetInMelody($n)\n';
  static String screenText(String t) => 'import rcu\nrcu.SetDisplayStr("${t.replaceAll(RegExp(r'[^A-Za-z0-9 !?.:-]'), '')}")\n';

  // ---------- תשובות ----------

  static bool hasRawPrompt(List<int> b) {
    final s = latin1.decode(b, allowInvalid: true);
    final i = s.lastIndexOf('raw REPL');
    return i >= 0 && s.indexOf('>', i) > i;
  }

  /// התוכנית התקבלה (raw REPL מחזיר "OK").
  static bool accepted(List<int> b) => _indexOf(b, const [0x4f, 0x4b]) >= 0;

  /// תוצאת הרצה: OK <stdout> 04 <stderr> 04 >
  static ReplResult? result(List<int> b) {
    final ok = _indexOf(b, const [0x4f, 0x4b]);
    if (ok < 0) return null;
    final d1 = b.indexOf(ctrlD, ok + 2);
    if (d1 < 0) return null;
    final d2 = b.indexOf(ctrlD, d1 + 1);
    if (d2 < 0) return null;
    final gt = b.indexOf(0x3e, d2 + 1);
    if (gt < 0) return null;
    return ReplResult(
      latin1.decode(b.sublist(ok + 2, d1), allowInvalid: true),
      latin1.decode(b.sublist(d1 + 1, d2), allowInvalid: true),
    );
  }

  static int _indexOf(List<int> b, List<int> pat) {
    for (var i = 0; i + pat.length <= b.length; i++) {
      var m = true;
      for (var j = 0; j < pat.length; j++) {
        if (b[i + j] != pat[j]) {
          m = false;
          break;
        }
      }
      if (m) return i;
    }
    return -1;
  }
}

class ReplResult {
  final String stdout, stderr;
  const ReplResult(this.stdout, this.stderr);
  bool get ok => stderr.trim().isEmpty;
}

/// הגדרות מנועים — כיוון ההרכבה משתנה מרובוט לרובוט.
class M5MotorConfig {
  int leftPort; // 1 = M1
  /// ברובוט M5 המנועים מורכבים במראה: כדי לנסוע קדימה הם מסתובבים בכיוונים מנוגדים.
  bool invertLeft, invertRight;
  int speed; // 0..100
  static const maxSpeed = 60;
  Duration pulse;

  M5MotorConfig({this.leftPort = 1, this.invertLeft = false, this.invertRight = true, this.speed = 40, this.pulse = const Duration(milliseconds: 1200)});

  /// מתחת למהירות הזו המנועים לרוב לא מצליחים להזיז את הרובוט.
  static const minEffective = 20;

  int get rightPort => leftPort == 1 ? 2 : 1;

  /// גלגל שמאל/ימין (-1..1) → מהירויות M1, M2 (שלמים, מוגבלים).
  (int, int) toPorts(double left, double right) {
    final s = speed.clamp(0, maxSpeed);
    int lift(double v) {
      final x = (v.clamp(-1, 1) * s).round();
      if (x == 0) return 0;
      return x.abs() < minEffective ? x.sign * minEffective : x; // לא שולחים מהירות חלשה מדי
    }

    var l = lift(left);
    var r = lift(right);
    if (invertLeft) l = -l;
    if (invertRight) r = -r;
    return leftPort == 1 ? (l, r) : (r, l);
  }

  Map<String, dynamic> toJson() => {'leftPort': leftPort, 'invertLeft': invertLeft, 'invertRight': invertRight, 'speed': speed};
  static M5MotorConfig fromJson(Map<String, dynamic> j) => M5MotorConfig(
        leftPort: j['leftPort'] as int? ?? 1,
        invertLeft: j['invertLeft'] as bool? ?? false,
        invertRight: j['invertRight'] as bool? ?? true,
        speed: j['speed'] as int? ?? 40,
      );
}
