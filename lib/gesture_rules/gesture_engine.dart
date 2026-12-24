import 'gesture.dart';

/// הופך זרם מחוות גולמיות לפקודות בטוחות:
/// - יציבות: מחווה חייבת להופיע [stableFrames] מסגרות רצופות (סף ביטחון).
/// - השהיה: [cooldown] בין שינויי פקודה (חוץ מעצירה — תמיד מיידית).
/// - מניעת כפילויות: אותה פקודה לא נשלחת שוב, רק "רענון" כל [keepAlive].
/// - עצירה כשאין יד [noHandTimeout], כשהאפליקציה ברקע או כשהחיבור אבד.
class GestureEngine {
  final GestureMapping mapping;
  final int stableFrames;
  final Duration cooldown;
  final Duration noHandTimeout;
  final Duration keepAlive;
  final void Function(RobotCommand cmd, {required bool refresh}) onCommand;

  GestureEngine({
    required this.onCommand,
    this.mapping = GestureMapping.standard,
    this.stableFrames = 4,
    this.cooldown = const Duration(milliseconds: 350),
    this.noHandTimeout = const Duration(milliseconds: 400),
    this.keepAlive = const Duration(milliseconds: 500),
  });

  Gesture _candidate = Gesture.none;
  int _count = 0;
  RobotCommand? _current;
  DateTime? _lastChange;
  DateTime? _lastSent;
  DateTime? _lastHand;
  bool _paused = false;

  RobotCommand? get current => _current;
  Gesture get candidate => _candidate;

  /// 0..1 — כמה קרוב המועמד הנוכחי ליציבות (לתצוגת "פס ביטחון").
  double get confidence => _candidate == Gesture.none ? 0 : (_count / stableFrames).clamp(0, 1).toDouble();

  void feed(Gesture g, DateTime now) {
    if (_paused) return;
    if (g != Gesture.none) _lastHand = now;

    if (g == _candidate) {
      _count++;
    } else {
      _candidate = g;
      _count = 1;
    }

    // עצירה כשהיד נעלמה
    if (g == Gesture.none) {
      final last = _lastHand;
      if (_current != null && _current != RobotCommand.stop && (last == null || now.difference(last) >= noHandTimeout)) {
        _emit(RobotCommand.stop, now);
      }
      return;
    }

    final cmd = mapping.commandFor(g);
    if (cmd == null) return;

    // אגרוף → עצירה מיידית, בלי סף ובלי השהיה
    if (cmd == RobotCommand.stop) {
      if (_current != RobotCommand.stop) _emit(RobotCommand.stop, now);
      return;
    }

    if (_count < stableFrames) return;

    if (cmd == _current) {
      final sent = _lastSent;
      if (sent != null && now.difference(sent) >= keepAlive) {
        _lastSent = now;
        onCommand(cmd, refresh: true);
      }
      return;
    }

    final changed = _lastChange;
    if (changed != null && now.difference(changed) < cooldown) return;
    _emit(cmd, now);
  }

  /// בדיקה תקופתית גם כשאין מסגרות (למשל המצלמה נתקעה).
  void tick(DateTime now) {
    if (_paused) return;
    final last = _lastHand;
    if (_current != null && _current != RobotCommand.stop && (last == null || now.difference(last) >= noHandTimeout)) {
      _emit(RobotCommand.stop, now);
    }
  }

  /// אפליקציה ברקע / חיבור אבד / כפתור חירום.
  void forceStop(DateTime now, {bool pause = false}) {
    _paused = pause;
    _candidate = Gesture.none;
    _count = 0;
    _emit(RobotCommand.stop, now);
  }

  void resume() => _paused = false;

  /// פעולה שלמה (ריקוד, פנייה מכרטיס, פקודה קולית) מחליפה את התנועה הנוכחית: שוכחים אותה בלי לשלוח "עצור",
  /// אחרת העצירה של התנועה הקודמת קוטעת את הפעולה החדשה אחרי פחות מחצי שנייה.
  void reset() {
    _current = null;
    _candidate = Gesture.none;
    _count = 0;
  }

  /// רואים סימן בזמן שהמנוע לא מקבל מסגרות (פעולה שלמה רצה) — שלא ייחשב "אין יד" כשהיא מסתיימת.
  void touch(DateTime now) => _lastHand = now;

  void _emit(RobotCommand cmd, DateTime now) {
    _current = cmd;
    _lastChange = now;
    _lastSent = now;
    onCommand(cmd, refresh: false);
  }
}
