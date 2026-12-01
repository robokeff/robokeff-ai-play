import '../media/led_drawing.dart';
import '../media/melody.dart';
import 'blocks.dart';

/// מה שהמפרש צריך מהסביבה (רובוט במסך, או בדיקות).
abstract class BlockHost {
  Future<void> action(Block b); // action / motorOn / stop / beep
  Future<void> led(int code);
  Future<double?> sensor(SensorKind k);
  Future<void> delay(Duration d);
  void onBlock(Block b) {}

  /// ציור על המסך לזמן מוגבל (ברירת מחדל: רק ממתינים).
  Future<void> drawing(LedDrawing d, double seconds) => delay(Duration(milliseconds: (seconds * 1000).round()));

  /// טקסט על מסך הבקר (ברירת מחדל: ממתינים כזמן ההצגה).
  Future<void> text(String t, bool scrolling, double seconds) => delay(Duration(milliseconds: (seconds * 1000).round()));

  /// 🎤 האם שמעו את [phrase] מאז הבדיקה הקודמת (ברירת מחדל: אין מיקרופון).
  Future<bool> heard(String phrase) async => false;

  /// מנגינה (ברירת מחדל: רק ממתינים את אורך המנגינה).
  Future<void> melody(Melody m) => delay(Duration(milliseconds: (m.totalSeconds * 1000).round()));
}

class RunCancelled implements Exception {}

/// מריץ תוכנית בלוקים. בטוח לילדים: עצירה בכל רגע, מגבלת צעדים ומגבלת זמן.
class BlockRunner {
  final BlockHost host;
  final int maxSteps;
  final Duration maxTime;
  final DateTime Function() now;
  bool _cancel = false;
  int steps = 0;
  late DateTime _start;
  String? stoppedBecause;

  BlockRunner(this.host, {this.maxSteps = 5000, this.maxTime = const Duration(minutes: 2), DateTime Function()? clock})
      : now = clock ?? DateTime.now;

  void cancel() => _cancel = true;

  Future<void> run(List<Block> program) async {
    _start = now();
    steps = 0;
    try {
      await _list(program);
    } on RunCancelled {
      // נעצר
    } finally {
      await host.action(Block(BlockType.stop));
    }
  }

  void _guard() {
    if (_cancel) {
      stoppedBecause ??= 'נעצר';
      throw RunCancelled();
    }
    if (++steps > maxSteps) {
      stoppedBecause = 'יותר מדי צעדים — התוכנית נעצרה';
      throw RunCancelled();
    }
    if (now().difference(_start) > maxTime) {
      stoppedBecause = 'עבר הזמן המקסימלי — התוכנית נעצרה';
      throw RunCancelled();
    }
  }

  Future<void> _list(List<Block> bs) async {
    for (final b in bs) {
      await _one(b);
    }
  }

  Future<bool> test(Block b) async {
    final v = await host.sensor(b.sensor);
    if (v == null) return false; // חיישן לא מחובר — התנאי לא מתקיים
    if (isTouch(b.sensor)) return (v > 0) == (b.value > 0);
    return switch (b.cmp) {
      Cmp.less => v < b.value,
      Cmp.greater => v > b.value,
      Cmp.equal => (v - b.value).abs() < 0.5,
    };
  }

  Future<void> _one(Block b) async {
    _guard();
    host.onBlock(b);
    switch (b.type) {
      case BlockType.action:
      case BlockType.turnDeg:
      case BlockType.driveCm:
      case BlockType.driveSync:
      case BlockType.motorDeg:
      case BlockType.motorOn:
      case BlockType.stop:
      case BlockType.beep:
        await host.action(b);
      case BlockType.led:
        await host.led(b.led);
      case BlockType.wait:
        await _sleep(Duration(milliseconds: (b.seconds.clamp(0, 60) * 1000).round()));
      case BlockType.repeat:
        for (var i = 0; i < b.times.clamp(0, 100); i++) {
          await _list(b.body);
          _guard();
        }
      case BlockType.forever:
        while (true) {
          await _list(b.body);
          _guard();
          await host.delay(const Duration(milliseconds: 20)); // לא לחנוק את האפליקציה
        }
      case BlockType.ifSensor:
        await _list(await test(b) ? b.body : b.elseBody);
      case BlockType.drawing:
        final d = b.drawing;
        if (d != null) await host.drawing(d, b.showSeconds.clamp(0.1, 60).toDouble());
      case BlockType.melody:
        final m = b.melody;
        if (m != null) await host.melody(m);
      case BlockType.text:
        await host.text(b.text, b.scrolling, b.showSeconds.clamp(0.05, 5).toDouble());
      case BlockType.waitUntil:
        while (!await test(b)) {
          _guard();
          await host.delay(const Duration(milliseconds: 150));
        }
      case BlockType.waitVoice:
        while (!await host.heard(b.text)) {
          _guard();
          await host.delay(const Duration(milliseconds: 120));
        }
      case BlockType.ifVoice:
        await _list(await host.heard(b.text) ? b.body : b.elseBody);
    }
  }

  /// המתנה שאפשר לעצור באמצע.
  Future<void> _sleep(Duration d) async {
    var left = d;
    const tick = Duration(milliseconds: 100);
    while (left > Duration.zero) {
      if (_cancel) throw RunCancelled();
      final t = left < tick ? left : tick;
      await host.delay(t);
      left -= t;
    }
  }
}
