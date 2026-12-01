import 'dart:convert';

import '../game_engine/actions.dart';
import '../gesture_rules/gesture.dart';
import '../m5_protocol/m5_repl.dart';
import '../media/hebrew_display.dart';
import '../media/led_drawing.dart';
import '../media/melody.dart';

/// סוגי בלוקים בתכנות של Aikeff.
enum BlockType {
  turnDeg, // פנייה במעלות (motor = ימינה/שמאלה, value = מעלות)
  driveCm, // נסיעה ישרה מסונכרנת למרחק (motor = קדימה/אחורה, value = ס״מ)
  driveSync, // נסיעה ישרה מסונכרנת לפי זמן (motor, seconds)
  motorDeg, // מנוע M1/M2 לפי מעלות (times = יציאה, value = מעלות) — מנוע BE-3581
  waitVoice, // 🎤 חכה עד שאומרים [text]
  ifVoice, // 🎤 אם שומעים [text] (body / elseBody)
  action, // פעולה מוכנה (נפנוף, ריקוד…)
  motorOn, // להתחיל לנסוע/לפנות בלי לעצור
  stop, // לעצור
  led, // צבע נורה
  beep, // צליל
  wait, // לחכות X שניות
  repeat, // לחזור N פעמים
  forever, // לחזור לתמיד (עד עצירה / מגבלת זמן)
  ifSensor, // אם … אז … אחרת
  waitUntil, // לחכות עד ש…
  drawing, // ציור על מסך הלד
  melody, // מנגינה
  text, // טקסט על מסך הבקר (עברית/אנגלית)
}

enum SensorKind { distance, tiltX, tiltY, color, touchLeft, touchRight, touchExt }

enum Cmp { less, greater, equal }

const sensorNames = {
  SensorKind.distance: 'מרחק',
  SensorKind.tiltX: 'הטיה X',
  SensorKind.tiltY: 'הטיה Y',
  SensorKind.color: 'חיישן צבע',
  SensorKind.touchLeft: 'מגע שמאל',
  SensorKind.touchRight: 'מגע ימין',
  SensorKind.touchExt: 'חיישן מגע',
};

const cmpNames = {Cmp.less: 'קטן מ', Cmp.greater: 'גדול מ', Cmp.equal: 'שווה ל'};

bool isTouch(SensorKind s) => s == SensorKind.touchLeft || s == SensorKind.touchRight || s == SensorKind.touchExt;

class Block {
  BlockType type;
  RobotAction action;
  RobotCommand motor;
  int led;
  double seconds;
  int times;
  SensorKind sensor;
  Cmp cmp;
  double value;
  List<Block> body;
  List<Block> elseBody;
  LedDrawing? drawing;
  double showSeconds;
  Melody? melody;
  String text;
  bool scrolling;

  Block(this.type,
      {this.action = RobotAction.wave,
      this.motor = RobotCommand.forward,
      this.led = 2,
      this.seconds = 1,
      this.times = 3,
      this.sensor = SensorKind.distance,
      this.cmp = Cmp.less,
      this.value = 20,
      List<Block>? body,
      List<Block>? elseBody,
      this.drawing,
      this.showSeconds = 1,
      this.melody,
      this.text = 'שלום',
      this.scrolling = false})
      : body = body ?? [],
        elseBody = elseBody ?? [];

  bool get isContainer => type == BlockType.repeat || type == BlockType.forever || type == BlockType.ifSensor || type == BlockType.ifVoice;

  Map<String, dynamic> toJson() => {
        't': type.name,
        if (type == BlockType.action) 'a': action.name,
        if (type == BlockType.motorOn || type == BlockType.turnDeg || type == BlockType.driveCm || type == BlockType.driveSync) 'm': motor.name,
        if (type == BlockType.turnDeg || type == BlockType.driveCm) 'v': value,
        if (type == BlockType.driveSync) 's': seconds,
        if (type == BlockType.motorDeg) ...{'n': times, 'v': value},
        if (type == BlockType.led) 'l': led,
        if (type == BlockType.wait) 's': seconds,
        if (type == BlockType.repeat) 'n': times,
        if (type == BlockType.ifSensor || type == BlockType.waitUntil) ...{'sn': sensor.name, 'c': cmp.name, 'v': value},
        if (type == BlockType.drawing && drawing != null) ...{'d': drawing!.toJson(), 'ds': showSeconds},
        if (type == BlockType.melody && melody != null) 'ml': melody!.toJson(),
        if (type == BlockType.text) ...{'tx': text, 'sc': scrolling, 'ds': showSeconds},
        if (type == BlockType.waitVoice || type == BlockType.ifVoice) 'tx': text,
        if (body.isNotEmpty) 'b': body.map((b) => b.toJson()).toList(),
        if (elseBody.isNotEmpty) 'e': elseBody.map((b) => b.toJson()).toList(),
      };

  static T _enum<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.where((v) => v.name == name).firstOrNull ?? fallback;

  static Block fromJson(Map<String, dynamic> j) => Block(
        _enum(BlockType.values, j['t'], BlockType.wait),
        action: _enum(RobotAction.values, j['a'], RobotAction.wave),
        motor: _enum(RobotCommand.values, j['m'], RobotCommand.forward),
        led: (j['l'] as num?)?.toInt() ?? 2,
        seconds: (j['s'] as num?)?.toDouble() ?? 1,
        times: (j['n'] as num?)?.toInt() ?? 3,
        sensor: _enum(SensorKind.values, j['sn'], SensorKind.distance),
        cmp: _enum(Cmp.values, j['c'], Cmp.less),
        value: (j['v'] as num?)?.toDouble() ?? 20,
        body: ((j['b'] as List?) ?? []).map((e) => Block.fromJson(e as Map<String, dynamic>)).toList(),
        elseBody: ((j['e'] as List?) ?? []).map((e) => Block.fromJson(e as Map<String, dynamic>)).toList(),
        drawing: j['d'] == null ? null : _try(() => LedDrawing.fromJson(j['d'] as Map<String, dynamic>)),
        showSeconds: (j['ds'] as num?)?.toDouble() ?? 1,
        melody: j['ml'] == null ? null : _try(() => Melody.fromJson(j['ml'] as Map<String, dynamic>)),
        text: j['tx']?.toString() ?? 'שלום',
        scrolling: j['sc'] == true,
      );

  static T? _try<T>(T Function() f) {
    try {
      return f();
    } catch (_) {
      return null;
    }
  }

  Block copy() => Block.fromJson(toJson());
}

const ledNames = {0: 'כבוי', 1: 'אדום', 2: 'ירוק', 3: 'כחול', 4: 'צהוב', 5: 'סגול', 6: 'תכלת', 7: 'לבן'};

const motorNames = {
  RobotCommand.forward: 'נסיעה קדימה',
  RobotCommand.backward: 'נסיעה אחורה',
  RobotCommand.turnLeft: 'פנייה שמאלה',
  RobotCommand.turnRight: 'פנייה ימינה',
  RobotCommand.stop: 'עצור',
};

String conditionText(Block b) {
  if (isTouch(b.sensor)) {
    final p = b.sensor == SensorKind.touchExt ? ' (P${M5Ports.touch})' : '';
    return '${sensorNames[b.sensor]}$p ${b.value > 0 ? 'לחוץ' : 'לא לחוץ'}';
  }
  final v = b.value % 1 == 0 ? b.value.toInt().toString() : b.value.toStringAsFixed(1);
  final port = switch (b.sensor) {
    SensorKind.distance => M5Ports.distance,
    SensorKind.tiltX || SensorKind.tiltY => M5Ports.tilt,
    SensorKind.color => M5Ports.color,
    SensorKind.touchExt => M5Ports.touch,
    _ => 0,
  };
  return '${sensorNames[b.sensor]}${port > 0 ? ' (P$port)' : ''} ${cmpNames[b.cmp]}$v';
}

/// תיאור בעברית של בלוק (לעורך ולתצוגת ההרצה).
String describe(Block b) => switch (b.type) {
      BlockType.action => '${actionInfo[b.action]!.emoji} ${actionInfo[b.action]!.name}',
      BlockType.motorOn => '🚗 ${motorNames[b.motor]} (ממשיך)',
      BlockType.turnDeg => '${b.motor == RobotCommand.turnLeft ? '↰ שמאלה' : '↱ ימינה'} ${b.value.round()}°',
      BlockType.driveCm => '🎯 ${b.motor == RobotCommand.backward ? 'אחורה' : 'קדימה'} ישר ${b.value.round()} ס״מ',
      BlockType.waitVoice => '🎤 חכה עד שאומרים "${b.text}"',
      BlockType.ifVoice => '🎤 אם שומעים "${b.text}"',
      BlockType.motorDeg => '⚙️ מנוע M${b.times == 2 ? 2 : 1} ${b.value.round()}° (BE-3581)',
      BlockType.driveSync => '🎯 ${b.motor == RobotCommand.backward ? 'אחורה' : 'קדימה'} ישר ${b.seconds % 1 == 0 ? b.seconds.toInt() : b.seconds} שניות',
      BlockType.stop => '■ עצור',
      BlockType.led => '💡 נורה: ${ledNames[b.led] ?? b.led}',
      BlockType.beep => '🔔 צפצוף',
      BlockType.wait => '⏱ חכה ${b.seconds % 1 == 0 ? b.seconds.toInt() : b.seconds} שניות',
      BlockType.repeat => '🔁 חזור ${b.times} פעמים',
      BlockType.forever => '♾ חזור לתמיד',
      BlockType.ifSensor => '❓ אם ${conditionText(b)}',
      BlockType.waitUntil => '⏳ חכה עד ש${conditionText(b)}',
      BlockType.drawing => '🖼 ציור: ${b.drawing?.name ?? '—'} · ${b.showSeconds % 1 == 0 ? b.showSeconds.toInt() : b.showSeconds} ש׳',
      BlockType.melody => '🎵 מנגינה: ${b.melody?.name ?? '—'}',
      BlockType.text => '🔤 על המסך: "${b.text}"${HebrewDisplay.hasHebrew(b.text) ? (b.scrolling ? ' (נע)' : '') : ''}',
    };

/// אותה תוכנית בלי צלילים ומנגינות (כשבוחרים "צלילים רק בטלפון").
/// האם התוכנית משתמשת בפקודות קוליות (הטלפון מקשיב — ולכן היא רצה מהטלפון).
bool usesVoice(List<Block> bs) =>
    bs.any((b) => b.type == BlockType.waitVoice || b.type == BlockType.ifVoice || usesVoice(b.body) || usesVoice(b.elseBody));

/// האם התוכנית משתמשת בתנועה מדויקת (צריך לשלוח לבקר את פונקציות המקודדים).
bool usesPrecise(List<Block> bs) => bs.any((b) =>
    b.type == BlockType.turnDeg ||
    b.type == BlockType.driveCm ||
    b.type == BlockType.driveSync ||
    b.type == BlockType.motorDeg ||
    (b.type == BlockType.action && (preciseTurns.containsKey(b.action) || b.action == RobotAction.straightSync)) ||
    usesPrecise(b.body) ||
    usesPrecise(b.elseBody));

List<Block> withoutSound(List<Block> bs) => [
      for (final b in bs)
        if (b.type != BlockType.beep && b.type != BlockType.melody && !(b.type == BlockType.action && b.action == RobotAction.beep))
          b.isContainer
              ? (b.copy()
                ..body = withoutSound(b.body)
                ..elseBody = withoutSound(b.elseBody))
              : b,
    ];

class BlockProgram {
  String name;
  List<Block> blocks;
  BlockProgram(this.name, [List<Block>? blocks]) : blocks = blocks ?? [];

  Map<String, dynamic> toJson() => {'name': name, 'blocks': blocks.map((b) => b.toJson()).toList()};
  static BlockProgram fromJson(Map<String, dynamic> j) => BlockProgram(
        j['name'] as String? ?? 'תוכנית',
        ((j['blocks'] as List?) ?? []).map((e) => Block.fromJson(e as Map<String, dynamic>)).toList(),
      );

  static String encodeAll(List<BlockProgram> ps) => jsonEncode(ps.map((p) => p.toJson()).toList());
  static List<BlockProgram> decodeAll(String? s) {
    if (s == null) return []; // משתמש חדש מתחיל ריק — הדוגמאות בקורס
    try {
      return (jsonDecode(s) as List).map((e) => fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  /// תוכניות לדוגמה — נקודת התחלה לילדים.
  static List<BlockProgram> examples() => [
        BlockProgram('ריקוד 3 פעמים', [
          Block(BlockType.led, led: 5),
          Block(BlockType.repeat, times: 3, body: [
            Block(BlockType.action, action: RobotAction.dance),
            Block(BlockType.beep),
          ]),
          Block(BlockType.led, led: 0),
        ]),
        BlockProgram('נוסע עד מכשול', [
          Block(BlockType.led, led: 2),
          Block(BlockType.motorOn, motor: RobotCommand.forward),
          Block(BlockType.waitUntil, sensor: SensorKind.distance, cmp: Cmp.less, value: 15),
          Block(BlockType.stop),
          Block(BlockType.led, led: 1),
          Block(BlockType.beep),
        ]),
        BlockProgram('רמזור', [
          Block(BlockType.repeat, times: 3, body: [
            Block(BlockType.led, led: 2),
            Block(BlockType.wait, seconds: 2),
            Block(BlockType.led, led: 4),
            Block(BlockType.wait, seconds: 1),
            Block(BlockType.led, led: 1),
            Block(BlockType.wait, seconds: 2),
          ]),
          Block(BlockType.led, led: 0),
        ]),
        BlockProgram('שומר הכפתור', [
          Block(BlockType.forever, body: [
            Block(BlockType.ifSensor, sensor: SensorKind.touchLeft, value: 1, body: [
              Block(BlockType.led, led: 1),
              Block(BlockType.beep),
            ], elseBody: [
              Block(BlockType.led, led: 3),
            ]),
            Block(BlockType.wait, seconds: 0.2),
          ]),
        ]),
      ];
}
