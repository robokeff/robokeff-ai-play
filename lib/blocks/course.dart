import '../game_engine/actions.dart';
import '../gesture_rules/gesture.dart';
import '../media/led_drawing.dart';
import '../media/melody.dart';
import 'blocks.dart';

/// שיעור בקורס: כותרת, מטרה, רמה — והתוכנית עצמה.
class CourseLesson {
  final int n;
  final String level, title, goal;
  final List<Block> Function() build;
  const CourseLesson(this.n, this.level, this.title, this.goal, this.build);
  BlockProgram program() => BlockProgram('$n. $title', build());
}

LedDrawing _d(int i) => LedDrawing.presets[i];
Melody _m(int i) => Melody.presets[i];
Block _a(RobotAction a) => Block(BlockType.action, action: a);
Block _w(double s) => Block(BlockType.wait, seconds: s);
Block _led(int c) => Block(BlockType.led, led: c);
Block _on(RobotCommand m) => Block(BlockType.motorOn, motor: m);
Block get _stop => Block(BlockType.stop);

/// קורס של 30 תוכניות לדוגמה — מהצעד הראשון ועד רובוט שמקשיב, מרגיש ומתמצא.
final course = <CourseLesson>[
  // ---------- רמה 1: צעדים ראשונים ----------
  CourseLesson(1, 'צעדים ראשונים', 'שלום רובוט', 'פקודה ראשונה: נופפים ומצפצפים.', () => [_a(RobotAction.wave), Block(BlockType.beep)]),
  CourseLesson(2, 'צעדים ראשונים', 'קדימה ואחורה', 'רצף: נוסעים קדימה, עוצרים, וחוזרים אחורה.',
      () => [_a(RobotAction.forward), _w(0.5), _a(RobotAction.backward)]),
  CourseLesson(3, 'צעדים ראשונים', 'רמזור', 'נורה מחליפה צבע: אדום, צהוב, ירוק — עם המתנה בין הצבעים.',
      () => [_led(1), _w(1.5), _led(4), _w(1), _led(2), _w(1.5), _led(0)]),
  CourseLesson(4, 'צעדים ראשונים', 'ריקוד קטן', 'כמה תנועות אחת אחרי השנייה.',
      () => [_a(RobotAction.dance), _a(RobotAction.spin), _a(RobotAction.armsUp), _a(RobotAction.nod)]),
  CourseLesson(5, 'צעדים ראשונים', 'שלום על המסך', 'כותבים מילה על מסך הבקר.',
      () => [Block(BlockType.text, text: 'שלום'), Block(BlockType.text, text: 'HI')]),
  CourseLesson(6, 'צעדים ראשונים', 'ציור חיוך', 'מציגים ציור על מסך הלד.', () => [Block(BlockType.drawing, drawing: _d(0), showSeconds: 2)]),

  // ---------- רמה 2: לולאות ----------
  CourseLesson(7, 'לולאות', 'צפצוף 3 פעמים', 'במקום לכתוב 3 בלוקים — "חזור 3 פעמים".',
      () => [Block(BlockType.repeat, times: 3, body: [Block(BlockType.beep), _w(0.4)])]),
  CourseLesson(8, 'לולאות', 'נורה מהבהבת', 'לולאה שמדליקה ומכבה את הנורה.',
      () => [Block(BlockType.repeat, times: 5, body: [_led(3), _w(0.3), _led(0), _w(0.3)])]),
  CourseLesson(9, 'לולאות', 'ריבוע', 'קדימה ופנייה 90° — ארבע פעמים = ריבוע.',
      () => [Block(BlockType.repeat, times: 4, body: [_a(RobotAction.forward), _a(RobotAction.right90)])]),
  CourseLesson(10, 'לולאות', 'משולש', 'שלוש פניות של 120° יוצרות משולש.', () => [
        Block(BlockType.repeat, times: 3, body: [
          Block(BlockType.driveCm, motor: RobotCommand.forward, value: 25),
          Block(BlockType.turnDeg, motor: RobotCommand.turnRight, value: 120),
        ])
      ]),
  CourseLesson(11, 'לולאות', 'מסיבת אורות', 'לולאה בתוך לולאה: צבעים מתחלפים וריקוד.', () => [
        Block(BlockType.repeat, times: 2, body: [
          Block(BlockType.repeat, times: 3, body: [_led(1), _w(0.2), _led(2), _w(0.2), _led(3), _w(0.2)]),
          _a(RobotAction.dance),
        ]),
        _led(0),
      ]),
  CourseLesson(12, 'לולאות', 'זיגזג', 'פונים ימינה ושמאלה לסירוגין.', () => [
        Block(BlockType.repeat, times: 3, body: [_a(RobotAction.forward), _a(RobotAction.right45), _a(RobotAction.forward), _a(RobotAction.left45)])
      ]),

  // ---------- רמה 3: אור, צליל ומסך ----------
  CourseLesson(13, 'אור, צליל ומסך', 'מנגינה ונורה', 'מנגנים מנגינה ומדליקים נורה.', () => [_led(4), Block(BlockType.melody, melody: _m(0)), _led(0)]),
  CourseLesson(14, 'אור, צליל ומסך', 'כרטיס ברכה', 'לב על המסך, מילה ומנגינה.', () => [
        Block(BlockType.drawing, drawing: _d(1), showSeconds: 1.5),
        Block(BlockType.text, text: 'מזל טוב', scrolling: true),
        Block(BlockType.melody, melody: _m(9)),
      ]),
  CourseLesson(15, 'אור, צליל ומסך', 'חץ מראה דרך', 'ציור חץ ואז פנייה לכיוון שלו.',
      () => [Block(BlockType.drawing, drawing: _d(2), showSeconds: 1), _a(RobotAction.right90), _a(RobotAction.forward)]),
  CourseLesson(16, 'אור, צליל ומסך', 'ספירה לאחור', 'ספירה על המסך ואז זינוק.', () => [
        Block(BlockType.text, text: '3', showSeconds: 0.8),
        Block(BlockType.text, text: '2', showSeconds: 0.8),
        Block(BlockType.text, text: '1', showSeconds: 0.8),
        Block(BlockType.beep),
        _a(RobotAction.forward),
      ]),

  // ---------- רמה 4: תנועה מדויקת ----------
  CourseLesson(17, 'תנועה מדויקת', 'ישר 50 ס״מ', 'נסיעה ישרה מסונכרנת למרחק מדויק.', () => [Block(BlockType.driveCm, motor: RobotCommand.forward, value: 50)]),
  CourseLesson(18, 'תנועה מדויקת', 'סיבוב שלם', 'פנייה של 360° במקום.', () => [Block(BlockType.turnDeg, motor: RobotCommand.turnLeft, value: 360)]),
  CourseLesson(19, 'תנועה מדויקת', 'הלוך וחזור', 'נוסעים, מסתובבים 180° וחוזרים לנקודת ההתחלה.', () => [
        Block(BlockType.driveCm, motor: RobotCommand.forward, value: 40),
        Block(BlockType.turnDeg, motor: RobotCommand.turnRight, value: 180),
        Block(BlockType.driveCm, motor: RobotCommand.forward, value: 40),
      ]),
  CourseLesson(20, 'תנועה מדויקת', 'מנוע לפי מעלות', 'מסובבים מנוע M1 בדיוק 360° (מנוע BE-3581).',
      () => [Block(BlockType.motorDeg, times: 1, value: 360), _w(0.5), Block(BlockType.motorDeg, times: 1, value: -360)]),

  // ---------- רמה 5: חיישנים ותנאים ----------
  CourseLesson(21, 'חיישנים ותנאים', 'עוצר לפני קיר', 'נוסעים עד שהמרחק קטן מ-15 ס״מ.', () => [
        _on(RobotCommand.forward),
        Block(BlockType.waitUntil, sensor: SensorKind.distance, cmp: Cmp.less, value: 15),
        _stop,
        Block(BlockType.beep),
      ]),
  CourseLesson(22, 'חיישנים ותנאים', 'שומר על מרחק', 'לנצח: קרוב מדי — אחורה, רחוק — קדימה.', () => [
        Block(BlockType.forever, body: [
          Block(BlockType.ifSensor, sensor: SensorKind.distance, cmp: Cmp.less, value: 20, body: [_on(RobotCommand.backward)], elseBody: [_on(RobotCommand.forward)]),
          _w(0.1),
        ])
      ]),
  CourseLesson(23, 'חיישנים ותנאים', 'נמנע ממכשולים', 'מכשול? מסתובבים ובוחרים דרך אחרת.', () => [
        Block(BlockType.forever, body: [
          Block(BlockType.ifSensor, sensor: SensorKind.distance, cmp: Cmp.less, value: 20, body: [
            _stop,
            _led(1),
            _a(RobotAction.right90),
            _led(2),
          ], elseBody: [
            _on(RobotCommand.forward)
          ]),
          _w(0.1),
        ])
      ]),
  CourseLesson(24, 'חיישנים ותנאים', 'לחצן מתחיל', 'מחכים ללחיצה על כפתור הבקר ורק אז נוסעים.', () => [
        Block(BlockType.text, text: 'GO?'),
        Block(BlockType.waitUntil, sensor: SensorKind.touchLeft, value: 1),
        _a(RobotAction.forward),
      ]),
  CourseLesson(25, 'חיישנים ותנאים', 'מד הטיה', 'הרובוט מוטה — הנורה נהיית אדומה.', () => [
        Block(BlockType.forever, body: [
          Block(BlockType.ifSensor, sensor: SensorKind.tiltX, cmp: Cmp.greater, value: 20, body: [_led(1), Block(BlockType.beep)], elseBody: [_led(2)]),
          _w(0.2),
        ])
      ]),
  CourseLesson(26, 'חיישנים ותנאים', 'אזעקה', 'מישהו מתקרב? אורות וצפצופים.', () => [
        Block(BlockType.forever, body: [
          Block(BlockType.ifSensor, sensor: SensorKind.distance, cmp: Cmp.less, value: 30, body: [
            Block(BlockType.repeat, times: 2, body: [_led(1), Block(BlockType.beep), _led(3), _w(0.2)]),
          ], elseBody: [
            _led(0)
          ]),
          _w(0.1),
        ])
      ]),

  // ---------- רמה 6: רובוט שמקשיב ----------
  CourseLesson(27, 'רובוט שמקשיב', 'מחכה לפקודה', 'התוכנית מחכה עד שאומרים "קדימה".',
      () => [Block(BlockType.text, text: '?'), Block(BlockType.waitVoice, text: 'קדימה'), _a(RobotAction.forward), Block(BlockType.beep)]),
  CourseLesson(28, 'רובוט שמקשיב', 'שלט קולי', 'מקשיבים כל הזמן: קדימה, ימינה, שמאלה, עצור.', () => [
        Block(BlockType.forever, body: [
          Block(BlockType.ifVoice, text: 'קדימה', body: [_a(RobotAction.forward)]),
          Block(BlockType.ifVoice, text: 'ימינה', body: [_a(RobotAction.right90)]),
          Block(BlockType.ifVoice, text: 'שמאלה', body: [_a(RobotAction.left90)]),
          Block(BlockType.ifVoice, text: 'עצור', body: [_stop]),
          _w(0.1),
        ])
      ]),
  CourseLesson(29, 'רובוט שמקשיב', 'מסיבה קולית', 'אומרים "מסיבה" — ריקוד, אורות ומנגינה.', () => [
        Block(BlockType.forever, body: [
          Block(BlockType.ifVoice, text: 'מסיבה', body: [
            _led(5),
            Block(BlockType.melody, melody: _m(7)),
            _a(RobotAction.dance),
            _led(0),
          ]),
          _w(0.1),
        ])
      ]),

  // ---------- פרויקט סיום ----------
  CourseLesson(30, 'פרויקט סיום', 'רובוט שומר', 'הכול יחד: מקשיב, מרגיש, מאיר ומצייר.', () => [
        Block(BlockType.drawing, drawing: _d(3), showSeconds: 1),
        Block(BlockType.text, text: 'שומר'),
        Block(BlockType.forever, body: [
          Block(BlockType.ifSensor, sensor: SensorKind.distance, cmp: Cmp.less, value: 25, body: [
            _led(1),
            Block(BlockType.beep),
            _a(RobotAction.backward),
          ], elseBody: [
            _led(2)
          ]),
          Block(BlockType.ifVoice, text: 'סיור', body: [
            Block(BlockType.repeat, times: 4, body: [Block(BlockType.driveCm, motor: RobotCommand.forward, value: 20), _a(RobotAction.right90)]),
          ]),
          Block(BlockType.ifVoice, text: 'שלום', body: [_a(RobotAction.wave), Block(BlockType.drawing, drawing: _d(0), showSeconds: 1)]),
          _w(0.1),
        ]),
      ]),
];
