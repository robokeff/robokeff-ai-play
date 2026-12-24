import 'gesture.dart';

/// מה קורה עם הסימנים בזמן שהרובוט מבצע פעולה שלמה (פנייה של 90°, ריקוד, רצף).
/// - סימן "עצור" (אגרוף, אדום, מבט למטה…) עוצר גם באמצע פעולה, אחרי [stopFrames] מסגרות יציבות.
/// - הסימן שהפעיל את הפעולה לא מפעיל אותה שוב כל עוד מחזיקים אותו. ברגע שהוריד/החליפו אותו
///   ([releaseFrames] מסגרות) — מותר להראות אותו שוב ולקבל פעולה נוספת.
class ProgramWatch {
  final int stopFrames, releaseFrames;
  ProgramWatch({this.stopFrames = 4, this.releaseFrames = 3});

  Gesture _trigger = Gesture.none;
  bool _released = false;
  int _stop = 0, _other = 0;

  bool get released => _released;

  /// [trigger] = הסימן שרואים כשהפעולה מתחילה.
  void start(Gesture trigger) {
    _trigger = trigger;
    _released = trigger == Gesture.none;
    _stop = _other = 0;
  }

  /// מסגרת אחת בזמן פעולה. מחזיר true כשצריך לעצור.
  bool feed(Gesture g, {required bool isStop}) {
    _other = g == _trigger ? 0 : _other + 1;
    if (_other >= releaseFrames) _released = true;
    // סימן עצירה שכבר היה מול המצלמה כשהפעולה התחילה (למשל בקול) נחשב רק אחרי שהורידו אותו
    _stop = isStop && (g != _trigger || _released) ? _stop + 1 : 0;
    return _stop >= stopFrames;
  }
}
