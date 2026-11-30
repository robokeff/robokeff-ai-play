import 'dart:async';
import 'dart:math' as math;

enum LinkState { disconnected, connecting, connected, weak }

class RobotStatus {
  final LinkState link;
  final String message;
  final String? deviceId;
  const RobotStatus(this.link, this.message, {this.deviceId});
}

/// נזרק כשפעולה דורשת פקודה שלא אומתה מול בקר אמיתי.
class PendingHardwareVerification implements Exception {
  final String what;
  PendingHardwareVerification(this.what);
  @override
  String toString() => 'pending hardware verification: $what';
}

/// ממשק אחיד לכל רובוט. ה-UI מכיר רק אותו.
abstract class RobotController {
  Stream<RobotStatus> get status;
  RobotStatus get lastStatus;
  Future<void> connect();
  Future<void> disconnect();

  /// נסיעה קדימה/אחורה. [speed] בין -1 ל-1. [maxDuration] — תנועה מוגבלת בזמן:
  /// אם לא מגיעה פקודה חדשה, הרובוט עוצר לבד.
  Future<void> drive(double speed, {Duration maxDuration});

  /// פנייה במקום. [direction] -1 שמאלה, 1 ימינה.
  Future<void> turn(double direction, {Duration maxDuration});
  Future<void> stop();
  Future<void> setLight(int r, int g, int b);
  Future<void> playSound(int tone);
  void dispose();
}

/// רובוט וירטואלי: מצב תנועה פשוט שה-UI מצייר.
class VirtualRobot extends RobotController {
  final _status = StreamController<RobotStatus>.broadcast();
  RobotStatus _last = const RobotStatus(LinkState.connected, 'רובוט וירטואלי מוכן');

  /// מיקום בזירה (0..1) וכיוון ברדיאנים (0 = למעלה).
  double x = 0.5, y = 0.7, heading = 0;
  double _speed = 0, _turn = 0;
  DateTime? _until;
  int lightColor = 0xFF4ADE80;
  final log = <String>[];

  static const _maxSpeed = 0.25; // יחידות זירה לשנייה
  static const _maxTurn = 2.2; // רדיאנים לשנייה

  @override
  Stream<RobotStatus> get status => _status.stream;
  @override
  RobotStatus get lastStatus => _last;

  bool get moving => _speed != 0 || _turn != 0;
  double get speed => _speed;

  @override
  Future<void> connect() async => _status.add(_last);
  @override
  Future<void> disconnect() async => stop();

  @override
  Future<void> drive(double speed, {Duration maxDuration = const Duration(milliseconds: 1200)}) async {
    _speed = speed.clamp(-1, 1).toDouble();
    _turn = 0;
    _until = DateTime.now().add(maxDuration);
    log.add('drive $speed');
  }

  @override
  Future<void> turn(double direction, {Duration maxDuration = const Duration(milliseconds: 1200)}) async {
    _turn = direction.clamp(-1, 1).toDouble();
    _speed = 0;
    _until = DateTime.now().add(maxDuration);
    log.add('turn $direction');
  }

  @override
  Future<void> stop() async {
    _speed = 0;
    _turn = 0;
    _until = null;
    log.add('stop');
  }

  @override
  Future<void> setLight(int r, int g, int b) async => lightColor = 0xFF000000 | (r << 16) | (g << 8) | b;
  @override
  Future<void> playSound(int tone) async => log.add('sound $tone');

  /// מתקדם בזמן. מחזיר true אם הרובוט נגע בקיר.
  bool step(Duration dt, {DateTime? now}) {
    final t = now ?? DateTime.now();
    final until = _until;
    if (until != null && t.isAfter(until)) {
      _speed = 0;
      _turn = 0;
      _until = null;
    }
    final s = dt.inMicroseconds / 1e6;
    heading += _turn * _maxTurn * s;
    x += math.sin(heading) * _speed * _maxSpeed * s;
    y -= math.cos(heading) * _speed * _maxSpeed * s;
    var bumped = false;
    if (x < 0.05 || x > 0.95 || y < 0.05 || y > 0.95) {
      bumped = true;
      x = x.clamp(0.05, 0.95).toDouble();
      y = y.clamp(0.05, 0.95).toDouble();
    }
    return bumped;
  }

  void reset() {
    x = 0.5;
    y = 0.7;
    heading = 0;
    stop();
  }

  @override
  void dispose() => _status.close();
}
