import '../gesture_rules/gesture.dart';

/// צעד בתוכנית של כרטיס: פקודה, משך ומהירות (0..1).
class CardStep {
  final RobotCommand cmd;
  final int ms;
  final double speed;

  /// פנייה בזווית מדויקת ברובוט האמיתי (מעלות). null = פנייה קצרה לפי זמן (נענוע, ריקוד).
  final int? deg;
  const CardStep(this.cmd, this.ms, [this.speed = 0.8, this.deg]);

  /// פנייה של [degrees] מעלות. במסך: הרובוט הווירטואלי מסתובב 126° בשנייה.
  const CardStep.turn(this.cmd, int degrees)
      : ms = degrees * 1000 ~/ 126,
        speed = 1,
        deg = degrees;
}

enum CardCategory { basic, sign, number, shape, animal, character }

const cardCategoryNames = {
  CardCategory.basic: 'בסיס',
  CardCategory.sign: 'תמרורים',
  CardCategory.number: 'מספרים',
  CardCategory.shape: 'צורות',
  CardCategory.animal: 'חיות',
  CardCategory.character: 'דמויות',
};

/// כרטיס Robokeff. על הכרטיס המודפס יש QR עם "ROBOKEFF:<code>".
/// כרטיס עם [gesture] פועל כל עוד מראים אותו; כרטיס עם [steps] מריץ תוכנית פעם אחת.
class RobotCard {
  final String code;
  final CardCategory category;
  final String name;
  final String action; // מה הרובוט עושה (לילד)
  final Gesture? gesture;
  final List<CardStep> steps;
  final bool beep;
  const RobotCard(this.code, this.category, this.name, this.action, {this.gesture, this.steps = const [], this.beep = false});
  bool get isProgram => gesture == null;
}

const _f = RobotCommand.forward, _b = RobotCommand.backward, _l = RobotCommand.turnLeft, _r = RobotCommand.turnRight, _s = RobotCommand.stop;

List<CardStep> _repeat(List<CardStep> s, int n) => [for (var i = 0; i < n; i++) ...s];

final robotCards = <RobotCard>[
  // בסיס
  const RobotCard('FORWARD', CardCategory.basic, 'קדימה', 'נוסע קדימה', gesture: Gesture.openHand),
  const RobotCard('STOP', CardCategory.basic, 'עצור', 'עוצר', gesture: Gesture.fist),
  const RobotCard('BACKWARD', CardCategory.basic, 'אחורה', 'נוסע אחורה', steps: [CardStep(_b, 1500)]),
  const RobotCard('LEFT', CardCategory.basic, 'שמאלה', 'פונה שמאלה', gesture: Gesture.handLeft),
  const RobotCard('RIGHT', CardCategory.basic, 'ימינה', 'פונה ימינה', gesture: Gesture.handRight),
  // תמרורים
  const RobotCard('SIGN_STOP', CardCategory.sign, 'תמרור עצור', 'עוצר מיד', gesture: Gesture.fist),
  const RobotCard('SIGN_GREEN', CardCategory.sign, 'רמזור ירוק', 'נוסע', gesture: Gesture.openHand),
  const RobotCard('SIGN_RIGHT', CardCategory.sign, 'חובה ימינה', 'פונה ימינה', gesture: Gesture.handRight),
  const RobotCard('SIGN_LEFT', CardCategory.sign, 'חובה שמאלה', 'פונה שמאלה', gesture: Gesture.handLeft),
  const RobotCard('SIGN_UTURN', CardCategory.sign, 'פרסה', 'מסתובב חצי סיבוב', steps: [CardStep.turn(_r, 180)]),
  const RobotCard('SIGN_SLOW', CardCategory.sign, 'האט', 'נוסע לאט', steps: [CardStep(_f, 2000, 0.35)]),
  // מספרים: N צעדים קדימה
  for (var n = 1; n <= 5; n++)
    RobotCard('NUM_$n', CardCategory.number, 'מספר $n', '$n צעדים קדימה', steps: _repeat(const [CardStep(_f, 600), CardStep(_s, 250)], n), beep: true),
  // צורות
  const RobotCard('SHAPE_CIRCLE', CardCategory.shape, 'עיגול', 'מסתובב סיבוב שלם', steps: [CardStep.turn(_r, 360)]),
  RobotCard('SHAPE_SQUARE', CardCategory.shape, 'ריבוע', 'נוסע בריבוע', steps: _repeat(const [CardStep(_f, 900), CardStep.turn(_r, 90)], 4)),
  RobotCard('SHAPE_TRIANGLE', CardCategory.shape, 'משולש', 'נוסע במשולש', steps: _repeat(const [CardStep(_f, 900), CardStep.turn(_r, 120)], 3)),
  RobotCard('SHAPE_STAR', CardCategory.shape, 'כוכב', 'רוקד כוכב', steps: _repeat(const [CardStep(_f, 400), CardStep(_r, 950, 0.8, 144)], 5)),
  // חיות
  RobotCard('ANIMAL_RABBIT', CardCategory.animal, 'ארנב', 'קופץ מהר קדימה', steps: _repeat(const [CardStep(_f, 300, 1), CardStep(_s, 200)], 5)),
  const RobotCard('ANIMAL_TURTLE', CardCategory.animal, 'צב', 'זוחל לאט לאט', steps: [CardStep(_f, 3000, 0.25)]),
  RobotCard('ANIMAL_SNAKE', CardCategory.animal, 'נחש', 'מתפתל בזיגזג',
      steps: _repeat(const [CardStep(_l, 300), CardStep(_f, 400), CardStep(_r, 600), CardStep(_f, 400), CardStep(_l, 300)], 2)),
  const RobotCard('ANIMAL_CAT', CardCategory.animal, 'חתול', 'מסתובב כמו חתול שרודף אחרי הזנב', steps: [CardStep.turn(_l, 360)]),
  RobotCard('ANIMAL_DOG', CardCategory.animal, 'כלב', 'מכשכש ונובח', steps: _repeat(const [CardStep(_l, 200), CardStep(_r, 200)], 4), beep: true),
  RobotCard('ANIMAL_BIRD', CardCategory.animal, 'ציפור', 'מנפנף ועף קדימה',
      steps: [..._repeat(const [CardStep(_l, 150), CardStep(_r, 150)], 3), const CardStep(_f, 1000, 1)]),
  // דמויות Robokeff
  RobotCard('CHAR_ROBI', CardCategory.character, 'רובי', 'רוקד ריקוד רובוטים',
      steps: _repeat(const [CardStep(_f, 300), CardStep(_l, 500), CardStep(_r, 1000), CardStep(_l, 500)], 2), beep: true),
  RobotCard('CHAR_KEFI', CardCategory.character, 'כיפי', 'אומר שלום ומנופף', steps: _repeat(const [CardStep(_l, 250), CardStep(_r, 250)], 3), beep: true),
  RobotCard('CHAR_ZAP', CardCategory.character, 'זאפ', 'דוהר במהירות הבזק', steps: const [CardStep(_f, 900, 1), CardStep.turn(_r, 180)]),
  RobotCard('CHAR_LULU', CardCategory.character, 'לולו', 'מסתובבת בעיגול רחב',
      steps: _repeat(const [CardStep(_f, 350), CardStep(_r, 350)], 8)),
];

final _byCode = {for (final c in robotCards) c.code: c};

/// מתוך טקסט QR: "ROBOKEFF:SHAPE_SQUARE" → הכרטיס, או null.
RobotCard? cardFromQr(String? text) {
  final t = (text ?? '').trim().toUpperCase();
  if (!t.startsWith('ROBOKEFF:')) return null;
  final code = t.substring(9);
  return _byCode[code] ?? (code == 'GO' ? _byCode['FORWARD'] : null);
}

int programMs(RobotCard c) => c.steps.fold(0, (a, s) => a + s.ms);
