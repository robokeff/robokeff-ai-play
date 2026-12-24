import 'dart:convert';
import 'dart:math' as math;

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
    // נעצר לבד בסוף הזמן. אם הפקודה הבאה קוטעת (Ctrl-C) — לא עוצרים, כדי שהתנועה תמשיך חלק
    // עד שהפקודה החדשה קובעת מהירות (אחרת הרובוט "נרעד" ולא זז). עצירה = stopAll.
    return 'import rcu\n'
        'import motor\n'
        'motor.SetMotor(1, $m1)\n'
        'motor.SetMotor(2, $m2)\n'
        'try:\n'
        '    rcu.SetWaitForTime($s)\n'
        '    motor.SetMotorStop(1)\n'
        '    motor.SetMotorStop(2)\n'
        'except KeyboardInterrupt:\n'
        '    pass\n';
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
  static String led(int code) => 'import sensor\nsensor.SetFullColorLed(${M5Ports.led}, $code)\n';

  static int ledCode(int r, int g, int b) {
    if (r < 40 && g < 40 && b < 40) return 0;
    if (r >= g && r >= b) return 1;
    if (g >= r && g >= b) return 2;
    return 3;
  }

  // ---------- נורת LED: כל הצבעים ----------

  /// פלטת הצבעים של SetFullColorLed. 0–4 ו-7 נגזרו מקוד האתר (כולל ערבוב ה-RGB שלו);
  /// 5 ו-6 לא מופיעים באתר — מסומנים "ניסיוני".
  static const ledPalette = <LedColor>[
    LedColor(0, 'כבוי', 0xFF3A3F4B, true),
    LedColor(1, 'אדום', 0xFFFF3B30, true),
    LedColor(2, 'ירוק', 0xFF34C759, true),
    LedColor(3, 'כחול', 0xFF2F6BFF, true),
    LedColor(4, 'צהוב', 0xFFFFD60A, true),
    LedColor(7, 'לבן', 0xFFFFFFFF, true),
    LedColor(6, 'תכלת', 0xFF32D2F5, true), // נבדק ברובוט: 6 = תכלת
    LedColor(5, 'סגול', 0xFFBF5AF2, true), // נבדק ברובוט: 5 = סגול
  ];

  /// קוד הפלטה לשילוב ערוצים דולקים (r,g,b). null = לא ידוע.
  static int? comboCode(bool r, bool g, bool b) => switch ((r, g, b)) {
        (false, false, false) => 0,
        (true, false, false) => 1,
        (false, true, false) => 2,
        (false, false, true) => 3,
        (true, true, false) => 4,
        (true, true, true) => 7,
        (false, true, true) => 6, // תכלת (ירוק+כחול)
        (true, false, true) => 5, // סגול (אדום+כחול)
      };

  /// צבע חופשי (RGB) בערבוב מהיר, בדיוק כמו "LED module RGB" באתר: מחזור של 20ms,
  /// כל ערוץ דולק לפי העוצמה שלו. הצבע מוצג [seconds] שניות ואז הנורה נכבית.
  static String rgbMix(int r, int g, int b, {double seconds = 2}) {
    const period = 0.02;
    final ch = [(r.clamp(0, 255), 0), (g.clamp(0, 255), 1), (b.clamp(0, 255), 2)]..sort((x, y) => y.$1.compareTo(x.$1));
    final steps = <(int, double)>[];
    void add(Set<int> on, int level) {
      if (level <= 0) return;
      final code = comboCode(on.contains(0), on.contains(1), on.contains(2))!;
      steps.add((code, period * level / 255));
    }
    add({ch[0].$2, ch[1].$2, ch[2].$2}, ch[2].$1);
    add({ch[0].$2, ch[1].$2}, ch[1].$1 - ch[2].$1);
    add({ch[0].$2}, ch[0].$1 - ch[1].$1);
    add({}, 255 - ch[0].$1);
    final cycles = (seconds.clamp(0.5, 10) / period).round();
    final body = steps.map((st) => '    sensor.SetFullColorLed(${M5Ports.led}, ${st.$1})\n    rcu.SetWaitForTime(${st.$2.toStringAsPrecision(5)})\n').join();
    return 'import rcu\nimport sensor\nfor _robokeff_rgb_cycle in range($cycles):\n${body}sensor.SetFullColorLed(${M5Ports.led}, 0)\n';
  }

  // ---------- חיישנים: קריאה אחת לכולם ----------

  /// תוכנית שמדפיסה את כל החיישנים בשורה אחת: ROBOKEFF_M5_SENSORS:dist=12,tilt0=…
  /// כל חיישן בתוך try — חיישן שלא מחובר מחזיר error ולא מפיל את השאר.
  /// חיישן מגע חיצוני (P1–P3): שם הפונקציה לא מתועד באתר — מחפשים בבקר את הפונקציה שקיימת.
  static const touchNames = ['GetTouch', 'GetTouchSensor', 'GetTouchKey', 'GetButton', 'GetKey', 'GetCollision', 'GetCollisionSensor', 'GetCrash'];
  static String get touchHelper => 'def _rk_touch(p):\n'
      '    for n in (${touchNames.map((n) => '"$n"').join(', ')}):\n'
      '        f = getattr(sensor, n, None)\n'
      '        if f:\n'
      '            try:\n'
      '                return f(p)\n'
      '            except Exception:\n'
      '                pass\n'
      '    return None\n';

  /// בדיקת מגע: מדפיס איזו פונקציה נמצאה, את הערך, ואת כל פונקציות Get שבבקר.
  static String get touchProbe => 'import sensor\n'
      'found = [n for n in (${touchNames.map((n) => '"$n"').join(', ')}) if hasattr(sensor, n)]\n'
      'v = None\n'
      'if found:\n'
      '    try:\n'
      '        v = getattr(sensor, found[0])(${M5Ports.touch})\n'
      '    except Exception as e:\n'
      '        v = "error:" + str(e)\n'
      'print("ROBOKEFF_TOUCH:" + (found[0] if found else "none") + "=" + str(v))\n'
      'print("ROBOKEFF_FNS:" + "|".join([n for n in dir(sensor) if n.startswith("Get")]))\n';

  static String get sensorSnapshot => 'import rcu\n'
      'try:\n'
      '    import sensor\n'
      'except ImportError:\n'
      '    sensor = None\n'
      'def _rk(k, f):\n'
      '    try:\n'
      '        return k + "=" + str(f())\n'
      '    except Exception:\n'
      '        return k + "=error"\n'
      '$touchHelper'
      'print("ROBOKEFF_M5_SENSORS:" + ",".join([\n'
      '    _rk("touch", lambda: _rk_touch(${M5Ports.touch})),\n'
      '    _rk("dist", lambda: sensor.GetHCSR04Data(${M5Ports.distance})),\n'
      '    _rk("tilt0", lambda: sensor.GetTiltAxis(${M5Ports.tilt}, 0)),\n'
      '    _rk("tilt1", lambda: sensor.GetTiltAxis(${M5Ports.tilt}, 1)),\n'
      '    _rk("tilt2", lambda: sensor.GetTiltAxis(${M5Ports.tilt}, 2)),\n'
      '    _rk("color", lambda: sensor.GetColorSensor(${M5Ports.color}, 4)),\n'
      '    _rk("btnL", lambda: rcu.GetRcuButton(1, 1)),\n'
      '    _rk("btnR", lambda: rcu.GetRcuButton(2, 1)),\n'
      ']))\n'
      'del _rk\n';

  /// מפרק את שורת החיישנים. ערך שאינו מספר/בוליאני → null.
  static Map<String, double?> parseSensors(String stdout) {
    final m = RegExp(r'ROBOKEFF_M5_SENSORS:(\S+)').firstMatch(stdout);
    if (m == null) return {};
    final out = <String, double?>{};
    for (final kv in m.group(1)!.split(',')) {
      final i = kv.indexOf('=');
      if (i <= 0) continue;
      final v = kv.substring(i + 1);
      out[kv.substring(0, i)] = v == 'True' ? 1 : (v == 'False' ? 0 : double.tryParse(v));
    }
    return out;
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

class LedColor {
  final int code;
  final String name;
  final int argb;
  final bool verified;
  const LedColor(this.code, this.name, this.argb, this.verified);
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
  static const maxSpeed = 100;
  Duration pulse;

  /// ימינה↔שמאלה הפוכים (בלי לשנות קדימה/אחורה).
  bool swapTurns = false;

  /// מידות הרובוט לתנועה מדויקת (ס״מ): קוטר גלגל, רוחב בין מרכזי הגלגלים, ומקדם כיול לפנייה.
  double wheelCm, trackCm, turnCal;

  /// תיקון תנופה בפנייה (מעלות גלגל): כמה הרובוט ממשיך להסתובב אחרי העצירה. נלמד לבד מכל פנייה.
  double turnLead = 6;

  /// מהירות פנייה (נפרדת ממהירות הנסיעה): פנייה במקום, פנייה במעלות, שלט וג'ויסטיק.
  int turnPower = 50;

  /// אחרי פנייה: [actual] כמה הגלגלים באמת הסתובבו מול [target]. מעדכן את התיקון בהדרגה.
  bool learnTurn(double actual, double target) {
    if (target < 20 || actual <= 0) return false;
    final over = actual - target;
    if (over.abs() > target * 0.35) return false; // מדידה חריגה (נתקע / הרימו את הרובוט)
    turnLead = (turnLead + (over * 0.5).clamp(-6, 6)).clamp(0, 30).toDouble();
    return true;
  }

  /// טווח הכיול. רחב, כי רובוט בלי מקודד יכול לפנות רבע ממה שביקשו.
  static const minTurnCal = 0.3, maxTurnCal = 6.0;

  /// ביקשנו [wanted] מעלות והרובוט פנה בפועל [measured] → מתקנים את הכיול לפי היחס.
  void calibrateTurn(double measured, {double wanted = 90}) {
    if (measured <= 0 || wanted <= 0) return;
    turnCal = double.parse((turnCal * wanted / measured).clamp(minTurnCal, maxTurnCal).toStringAsFixed(2));
  }

  M5MotorConfig(
      {this.leftPort = 1,
      this.invertLeft = false,
      this.invertRight = true,
      this.speed = 40,
      this.pulse = const Duration(milliseconds: 1200),
      this.wheelCm = 6,
      this.trackCm = 12,
      this.turnCal = 1.0});

  /// כמה מעלות כל גלגל צריך להסתובב כדי שהרובוט יסתובב [robotDeg] מעלות במקום.
  double turnMotorDegrees(double robotDeg) => robotDeg.abs() * trackCm / wheelCm * turnCal;

  /// כמה מעלות גלגל = [cm] סנטימטרים.
  double distanceMotorDegrees(double cm) => cm.abs() / (math.pi * wheelCm) * 360;

  /// סימן המנוע (1/-1) ל-M1 ול-M2 עבור גלגל שמאל/ימין — כולל ההיפוך של M5.
  (int, int) signs(double left, double right) {
    final (a, b) = toPorts(left, right);
    return (a >= 0 ? 1 : -1, b >= 0 ? 1 : -1);
  }

  /// מתחת למהירות הזו המנועים לרוב לא מצליחים להזיז את הרובוט.
  static const minEffective = 20;

  int get rightPort => leftPort == 1 ? 2 : 1;

  /// גלגל שמאל/ימין (-1..1) → מהירויות M1, M2 (שלמים, מוגבלים).
  (int, int) toPorts(double left, double right) => _ports(left, right, full: true);

  /// פנייה במקום צריכה יותר כוח מנסיעה ישרה (הגלגלים מחליקים) — לפחות [minTurn].
  static const minTurn = 30;
  int get turnSpeed => turnPower.clamp(minTurn, maxSpeed).toInt();

  /// ג'ויסטיק: יחסי בדיוק לתנועת האגודל (בלי "קפיצה" למהירות מלאה).
  (int, int) toPortsRaw(double left, double right) => _ports(left, right, full: false);

  (int, int) _ports(double left, double right, {required bool full}) {
    if (swapTurns) (left, right) = (right, left); // רק הפניות מתהפכות — קדימה נשאר קדימה
    final s = speed.clamp(0, maxSpeed);
    // גלגלים בכיוונים מנוגדים = פנייה במקום → כוח מינימלי לפנייה
    final spin = left * right < 0;
    final s0 = s;
    final sEff = spin ? turnSpeed : s0; // פנייה במקום — במהירות הפנייה שנבחרה
    int lift(double v) {
      // כל פקודה אמיתית (קדימה/אחורה/פנייה) מקבלת את המהירות המלאה שנבחרה בסרגל
      final f = !full ? v.clamp(-1, 1) : (v.abs() >= 0.5 ? v.sign : v.clamp(-1, 1) * 2);
      final x = (f * sEff).round();
      if (x == 0) return 0;
      return x.abs() < minEffective ? x.sign * minEffective : x; // לא שולחים מהירות חלשה מדי
    }

    var l = lift(left);
    var r = lift(right);
    if (invertLeft) l = -l;
    if (invertRight) r = -r;
    return leftPort == 1 ? (l, r) : (r, l);
  }

  Map<String, dynamic> toJson() =>
      {'swapTurns': swapTurns, 'leftPort': leftPort, 'invertLeft': invertLeft, 'invertRight': invertRight, 'speed': speed, 'wheelCm': wheelCm, 'trackCm': trackCm, 'turnCal': turnCal, 'turnLead2': turnLead, 'turnPower': turnPower};
  static M5MotorConfig fromJson(Map<String, dynamic> j) {
    final c = M5MotorConfig(
        leftPort: j['leftPort'] as int? ?? 1,
        invertLeft: j['invertLeft'] as bool? ?? false,
        invertRight: j['invertRight'] as bool? ?? true,
        speed: j['speed'] as int? ?? 40,
        wheelCm: (j['wheelCm'] as num?)?.toDouble() ?? 6,
        trackCm: (j['trackCm'] as num?)?.toDouble() ?? 12,
        turnCal: (j['turnCal'] as num?)?.toDouble() ?? 1.0,
      );
    c.swapTurns = j['swapTurns'] as bool? ?? false;
    c.turnPower = (j['turnPower'] as int?) ?? 50;
    c.turnLead = (j['turnLead2'] as num?)?.toDouble() ?? 6; // ערך ישן (turnLead) יכול היה ללמוד תנופה מגלגלים באוויר — מתחילים מחדש
    // מעבר מגרסה ישנה: "פניות הפוכות" החליף M1/M2 — וזה הפך גם את קדימה. עכשיו זו הגדרה נפרדת.
    if (!j.containsKey('swapTurns') && c.leftPort == 2) {
      c.leftPort = 1;
      c.swapTurns = true;
    }
    return c;
  }
}


/// לאיזו יציאה בבקר (P1/P2/P3) מחובר כל חיישן. זה משנה — הקוד שנשלח לבקר משתמש במספר הזה.
class M5Ports {
  static int distance = 1, tilt = 1, color = 1, led = 1, touch = 1;
  static const ports = [1, 2, 3];

  static Map<String, int> toJson() => {'distance': distance, 'tilt': tilt, 'color': color, 'led': led, 'touch': touch};
  static void fromJson(Map<String, dynamic> j) {
    int p(String k) => ((j[k] as int?) ?? 1).clamp(1, 3);
    distance = p('distance');
    tilt = p('tilt');
    color = p('color');
    led = p('led');
    touch = p('touch');
  }
}

/// תנועה מדויקת לפי המקודדים של המנועים (motor.GetMotorCode) — כמו באתר, עם שיפורים:
/// מהירות מתונה בפנייה, האטה לקראת היעד ועצירה מעט לפני (התנופה משלימה), וגלגל שהגיע — לא מופעל שוב.
/// הקוד מקוצר ונשלח רק מה שצריך — כדי שההעלאה לבקר תהיה מהירה.
class M5Motion {
  static const syncHelper = '''def _rk_sync(a,b,v,n,T):
 g=getattr(motor,'GetMotorCode',None)
 motor.SetMotor(1,a*v);motor.SetMotor(2,b*v)
 if not g:
  try:rcu.SetWaitForTime(n*0.02 if n>0 else T/(v*7.2))
  finally:motor.SetMotorStop(1);motor.SetMotorStop(2)
  return
 s=[g(1),g(2)];c=[a*v,b*v];k=0;d=[0,0];q=[0,0];bl=[0,0]
 try:
  while n<=0 or k<n:
   r=[abs(g(1)-s[0]),abs(g(2)-s[1])];k+=1
   if k==15:
    bl=[r[0]<2,r[1]<2]
    if bl[0] and bl[1]:
     rcu.SetWaitForTime(max(0,(n*0.02 if n>0 else T/(v*7.2))-0.3));break
   t=[r[1] if bl[0] else r[0],r[0] if bl[1] else r[1]]
   if T>0 and t[0]>=T and t[1]>=T:break
   e=0 if bl[0] or bl[1] else max(-v*.4,min(v*.4,(t[0]-t[1])*.35))
   w=v if T<=0 or T-min(t)>T*.25 else max(22,v*.5)
   for i in(0,1):
    if T>0 and t[i]>=T:
     if c[i]!=0:motor.SetMotorStop(i+1);c[i]=0
     continue
    if t[i]>q[i]:d[i]=0
    else:d[i]+=1
    q[i]=t[i]
    if T>0 and k>15 and d[i]>60:raise RuntimeError('ENCODER_STALLED')
    x=(a if i==0 else b)*int(max(15,min(100,w-e if i==0 else w+e)))
    if x!=c[i]:motor.SetMotor(i+1,x);c[i]=x
   rcu.SetWaitForTime(0.02)
   if k>3000:break
 finally:motor.SetMotorStop(1);motor.SetMotorStop(2)
''';

  /// פנייה במקום: [v] = המהירות מהסרגל, [T] = מעלות גלגל ליעד, [L] = תיקון תנופה (נלמד),
  /// [S] = כמה שניות לסובב כשאין מקודד שעובד (turnSeconds).
  /// שני הגלגלים מסונכרנים, האטה לקראת היעד (לא מתחת לכוח שמזיז את הרובוט), ואם הגלגלים נתקעים —
  /// מוסיפים כוח. אחרי העצירה מודדים, ואם חסר או עבר — תיקון קטן (עד 3 פעמים) עד שמגיעים ליעד.
  /// אין מקודד, או ששני המקודדים לא זזים אחרי 0.3 שניות → משלימים את הפנייה לפי שעון הבקר.
  /// בסוף מדפיס RKM:<מקודד 1>:<מקודד 2>:<יעד> — כדי שביומן יראו איך הפנייה נמדדה.
  static const turnHelper = '''def _rk_turn(a,b,v,T,L,S):
 g=getattr(motor,'GetMotorCode',None);W=rcu.SetWaitForTime
 try:from utime import ticks_ms as C
 except ImportError:C=None
 E=[0,0];H=[0,0];bl=[0,0];k=0;d=0;q=0;p=0;M=30;f=-1;c=[a*v,b*v]
 def R():
  for i in(0,1):
   n=g(i+1);x=n-H[i]
   if abs(x)>180 and abs(n)<=360 and abs(H[i])<=360:x+=-360 if x>0 else 360
   H[i]=n;E[i]+=x
  return abs(E[0]),abs(E[1])
 def N():return((C()-t0)&0x3fffffff)/1000 if C else k*.01
 def P():
  r=R();u=r[1] if bl[0] else r[0];y=r[0] if bl[1] else r[1]
  return u,y,(u+y)/2
 def Z():
  motor.SetMotorStop(1);motor.SetMotorStop(2);W(.15)
 try:
  try:R()
  except Exception:g=None
  E[0]=E[1]=0;t0=C() if C else 0
  motor.SetMotor(1,c[0]);motor.SetMotor(2,c[1])
  while 1:
   k+=1
   if g:u,y,t=P()
   if not any(bl)and(not g or 25<=k and N()>=.3 and min(E[0]*E[0],E[1]*E[1])<4):
    bl=[not g or abs(E[0])<2,not g or abs(E[1])<2]
    if all(bl):
     while N()<S and k<9000:k+=1;W(.01)
     break
    u,y,t=P()
   z=T-L-t
   if z<=0:break
   w=min(100,min(v,max(M,z*.8))+p)
   e=0 if any(bl) else max(-w*.4,min(w*.4,(u-y)*.6))
   for i,x in((0,a*int(max(M,min(100,w-e)))),(1,b*int(max(M,min(100,w+e))))):
    if x!=c[i]:motor.SetMotor(i+1,x);c[i]=x
   if t>q+.5:d=0;q=t
   else:d+=1
   if k>25 and d>30:
    p+=10;d=0
    if p>70:raise RuntimeError('ENCODER_STALLED')
   W(.01)
  Z()
  if not all(bl):
   f=P()[2]
   for j in range(3):
    z=T-P()[2]
    if abs(z)<=4:break
    h=1 if z>0 else -1;n=0
    motor.SetMotor(1,a*h*(M+p));motor.SetMotor(2,b*h*(M+p))
    while n<300:
     t=P()[2];n+=1
     if(h>0 and t>=T-2)or(h<0 and t<=T+2):break
     W(.01)
    Z()
 finally:motor.SetMotorStop(1);motor.SetMotorStop(2)
 if f>=0 and not any(bl):print('RKT:%d:%d'%(int(f),int(T)))
 print('RKM:%d:%d:%d'%(int(E[0]),int(E[1]),int(T)))
''';

  /// מנוע אחד (M1/M2) לפי מעלות — רק למנוע BE-3581 עם מקודד.
  static const motorDegHelper = '''def _rk_mdeg(p,v,T):
 g=getattr(motor,'GetMotorCode',None)
 if not g:raise RuntimeError('NO_ENCODER_BE3581')
 s=g(p);c=None;d=0;q=0;m=min(8,T*.04);u=1 if v>0 else -1;k=0
 try:
  while 1:
   t=abs(g(p)-s);k+=1
   if k==30 and t<2:raise RuntimeError('NO_ENCODER_BE3581')
   if t>=T-m:break
   x=v if T-t>T*.3 else u*min(abs(v),22)
   if x!=c:motor.SetMotor(p,x);c=x
   if t>q:d=0
   else:d+=1
   q=t
   if k>30 and d>150:raise RuntimeError('ENCODER_STALLED')
   rcu.SetWaitForTime(0.01)
 finally:motor.SetMotorStop(p)
''';

  /// רק הפונקציות שהקוד באמת משתמש בהן.
  static String helpersFor(String code) =>
      (code.contains('_rk_sync(') ? syncHelper : '') + (code.contains('_rk_turn(') ? turnHelper : '') + (code.contains('_rk_mdeg(') ? motorDegHelper : '');

  static String _n(double v) => v.toStringAsFixed(1);

  /// פנייה במעלות — במהירות שבחרו בסרגל (ההאטה לקראת היעד והתיקון הנלמד שומרים על הדיוק).
  static int turnSpeed(M5MotorConfig c) => c.turnPower.clamp(30, 100);

  /// כמה זמן לסובב כשאין מקודד שעובד. עד עכשיו הזמן חושב כאילו המנוע מגיע מיד ל-720° בשנייה בכוח מלא,
  /// ולכן הפנייה נעצרה הרבה לפני 90°. כאן: זמן התנעה, כוח שהולך על חיכוך (עד בערך 20), ומהירות על הרצפה
  /// לפי הדיווח מהרובוט האמיתי (הזמן הישן נתן כ-25° במקום 90°). זו הערכה: היא תלויה בסוללה וברצפה,
  /// והדיוק הסופי מגיע מהכיול ([M5MotorConfig.calibrateTurn]).
  static double turnSeconds(int v, double motorDeg) => 0.2 + motorDeg / (3.5 * (v.clamp(30, 100) - 20));

  static int driveSpeed(M5MotorConfig c) => c.speed.clamp(30, 60);

  /// פנייה במקום: [deg] חיובי = ימינה, שלילי = שמאלה.
  static String turnCall(M5MotorConfig c, double deg) {
    final (sa, sb) = deg >= 0 ? c.signs(1, -1) : c.signs(-1, 1);
    final t = c.turnMotorDegrees(deg);
    final v = turnSpeed(c);
    return '_rk_turn($sa, $sb, $v, ${_n(t)}, ${_n(c.turnLead.clamp(0, t * 0.25))}, ${turnSeconds(v, t).toStringAsFixed(2)})';
  }

  // ---- פנייה מהירה: פונקציית הפנייה נשארת בזיכרון הבקר, ומהפעם השנייה נשלחת רק שורה קצרה ----
  static const turnVersion = 6; // משנים כשמשנים את turnHelper

  /// טעינה מראש של פונקציית הפנייה (הרובוט לא זז).
  static const turnPreload = 'import rcu\nimport motor\n${turnHelper}_rkv=$turnVersion\n';

  /// פנייה + השארת הפונקציה בזיכרון.
  static String turnFull(String call) => '$turnPreload$call\n';

  /// פנייה כשהפונקציה כבר בבקר. אם היא לא שם (הבקר אותחל) — מדפיס RKNEED ולא זז.
  static String turnShort(String call) =>
      "import rcu\nimport motor\nif globals().get('_rkv')==$turnVersion:\n $call\nelse:print('RKNEED')\n";

  /// נסיעה ישרה מסונכרנת למרחק (ס״מ). שלילי = אחורה.
  static String driveCmCall(M5MotorConfig c, double cm) {
    final (sa, sb) = cm >= 0 ? c.signs(1, 1) : c.signs(-1, -1);
    return '_rk_sync($sa, $sb, ${driveSpeed(c)}, 0, ${_n(c.distanceMotorDegrees(cm))})';
  }

  /// נסיעה ישרה מסונכרנת לפי זמן (שניות).
  static String driveSecondsCall(M5MotorConfig c, double seconds, {bool forward = true}) {
    final (sa, sb) = forward ? c.signs(1, 1) : c.signs(-1, -1);
    return '_rk_sync($sa, $sb, ${driveSpeed(c)}, ${(seconds.clamp(0.1, 60) * 50).round()}, 0)';
  }

  /// מנוע M1/M2 מסתובב [deg] מעלות (שלילי = הכיוון ההפוך). מנוע BE-3581 בלבד.
  static String motorDegCall(M5MotorConfig c, int port, double deg) {
    final v = c.speed.clamp(20, 60) * (deg >= 0 ? 1 : -1);
    return '_rk_mdeg(${port == 2 ? 2 : 1}, $v, ${_n(deg.abs())})';
  }

  /// תוכנית שלמה לבקר עם פקודה אחת.
  static String program(String call) => 'import rcu\nimport motor\n${helpersFor(call)}$call\n';
}

/// "שלט מהיר": תוכנית קטנה שנשארת לרוץ בבקר ומקבלת שורות קצרות ("D,m1,m2") —
/// בלי להעלות תוכנית חדשה לכל תנועה. אם לא מגיעה פקודה 1.5 שניות — המנועים נעצרים.
class M5Driver {
  static String program(int ledPort) => '''import rcu,motor,sys
try:
 import sensor
except ImportError:
 sensor=None
try:
 import uselect as select
except ImportError:
 import select
p=select.poll();p.register(sys.stdin,select.POLLIN)
b='';w=0
print('RKDRV_READY')
try:
 while 1:
  if p.poll(20):
   ch=sys.stdin.read(1)
   if ch=='\\n':
    a=b.split(',');b=''
    if a[0]=='D':
     motor.SetMotor(1,int(a[1]));motor.SetMotor(2,int(a[2]))
    elif a[0]=='S':
     motor.SetMotorStop(1);motor.SetMotorStop(2)
    elif a[0]=='B':
     rcu.SetInSound(1047,150)
    elif a[0]=='L' and sensor:
     sensor.SetFullColorLed($ledPort,int(a[1]))
    w=0
    print('K')
   elif ch!='\\r':
    b+=ch
  else:
   w+=1
   if w==75:
    motor.SetMotorStop(1);motor.SetMotorStop(2)
finally:
 motor.SetMotorStop(1);motor.SetMotorStop(2)
''';
}
