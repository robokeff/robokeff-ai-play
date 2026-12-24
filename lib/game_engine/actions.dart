import '../gesture_rules/gesture.dart';
import '../vision/cards.dart';

/// פעולות שהילדים יכולים לבחור. כל פעולה עובדת גם ברכב וגם בדמות האדם.
enum RobotAction { forward, backward, left, right, stop, wave, armsUp, jump, dance, spin, nod, beep, forwardNonStop, backwardNonStop, left90, right90, left45, right45, straightSync }

class ActionInfo {
  final String name;
  final String emoji; // מוצג בכפתור (טקסט, לא אייקון)
  final int ms; // משך הפעולה כשהיא חלק מרצף
  final List<CardStep> carSteps; // מה הרכב עושה
  const ActionInfo(this.name, this.emoji, this.ms, this.carSteps);
}

const _f = RobotCommand.forward, _b = RobotCommand.backward, _l = RobotCommand.turnLeft, _r = RobotCommand.turnRight, _s = RobotCommand.stop;

const actionInfo = <RobotAction, ActionInfo>{
  RobotAction.forward: ActionInfo('קדימה', '⬆', 900, [CardStep(_f, 900)]),
  RobotAction.backward: ActionInfo('אחורה', '⬇', 900, [CardStep(_b, 900)]),
  RobotAction.left: ActionInfo('שמאלה', '⬅', 700, [CardStep(_l, 700)]),
  RobotAction.right: ActionInfo('ימינה', '➡', 700, [CardStep(_r, 700)]),
  RobotAction.stop: ActionInfo('עצור', '■', 400, [CardStep(_s, 400)]),
  RobotAction.wave: ActionInfo('נפנוף', '👋', 1200, [CardStep(_l, 200), CardStep(_r, 200), CardStep(_l, 200), CardStep(_r, 200)]),
  RobotAction.armsUp: ActionInfo('ידיים למעלה', '🙌', 1000, [CardStep(_s, 1000)]),
  RobotAction.jump: ActionInfo('קפיצה', '⤴', 800, [CardStep(_f, 350, 1), CardStep(_s, 300)]),
  RobotAction.dance: ActionInfo('ריקוד', '💃', 2000, [CardStep(_l, 400), CardStep(_r, 800), CardStep(_l, 400), CardStep(_f, 300)]),
  RobotAction.spin: ActionInfo('סיבוב', '🔄', 1400, [CardStep(_r, 1400, 0.8, 360)]),
  RobotAction.nod: ActionInfo('הנהון', '🙂', 900, [CardStep(_f, 150, 0.4), CardStep(_s, 150), CardStep(_f, 150, 0.4)]),
  RobotAction.beep: ActionInfo('צפצוף', '🔔', 400, [CardStep(_s, 400)]),
  RobotAction.forwardNonStop: ActionInfo('קדימה בלי הגבלה', '⏫', 900, [CardStep(_f, 900)]),
  RobotAction.backwardNonStop: ActionInfo('אחורה בלי הגבלה', '⏬', 900, [CardStep(_b, 900)]),
  RobotAction.left90: ActionInfo('שמאלה 90°', '↰', 714, [CardStep(_l, 714, 1)]),
  RobotAction.right90: ActionInfo('ימינה 90°', '↱', 714, [CardStep(_r, 714, 1)]),
  RobotAction.left45: ActionInfo('שמאלה 45°', '↖', 357, [CardStep(_l, 357, 1)]),
  RobotAction.right45: ActionInfo('ימינה 45°', '↗', 357, [CardStep(_r, 357, 1)]),
  RobotAction.straightSync: ActionInfo('ישר מסונכרן', '🎯', 2000, [CardStep(_f, 2000)]),
};

/// פניות מדויקות במעלות (חיובי = ימינה). ברובוט — לפי המקודדים והמידות שהוגדרו.
const preciseTurns = {RobotAction.left90: -90.0, RobotAction.right90: 90.0, RobotAction.left45: -45.0, RobotAction.right45: 45.0};

/// בתוכניות בלוקים גם "ימינה"/"שמאלה" הרגילים = פנייה של 90° לפי קוטר הגלגל והמרחק בין הגלגלים.
const blockTurns = {...preciseTurns, RobotAction.left: -90.0, RobotAction.right: 90.0};

/// נסיעה בלי הגבלת זמן — ממשיכה עד שמגיעה פקודת עצירה.
const nonStopActions = {RobotAction.forwardNonStop: RobotCommand.forward, RobotAction.backwardNonStop: RobotCommand.backward};

/// פעולות תנועה פשוטות — כשהן לבד, הן "מתמשכות" כל עוד מראים את הסימן.
const motionActions = {RobotAction.forward, RobotAction.backward, RobotAction.left, RobotAction.right, RobotAction.stop};

RobotCommand? motionCommand(RobotAction a) => switch (a) {
      RobotAction.forward => RobotCommand.forward,
      RobotAction.backward => RobotCommand.backward,
      RobotAction.left => RobotCommand.turnLeft,
      RobotAction.right => RobotCommand.turnRight,
      RobotAction.stop => RobotCommand.stop,
      _ => null,
    };

RobotAction actionFromCommand(RobotCommand c) => switch (c) {
      RobotCommand.forward => RobotAction.forward,
      RobotCommand.backward => RobotAction.backward,
      RobotCommand.turnLeft => RobotAction.left,
      RobotCommand.turnRight => RobotAction.right,
      RobotCommand.stop => RobotAction.stop,
    };
