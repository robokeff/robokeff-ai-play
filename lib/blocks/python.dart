import '../game_engine/actions.dart';
import '../gesture_rules/gesture.dart';
import '../m5_protocol/m5_repl.dart';
import '../media/hebrew_display.dart';
import '../vision/cards.dart';
import 'blocks.dart';

/// מתרגם תוכנית בלוקים ל-MicroPython שרץ על בקר M5 — כמו שהאתר "מתכנתים בכיף" עושה.
/// בטיחות: מגבלת זמן כוללת, בדיקה בכל לולאה והמתנה, ו-finally שעוצר את המנועים.
class BlockPython {
  final M5MotorConfig cfg;
  final int maxSeconds;
  BlockPython(this.cfg, {this.maxSeconds = 60});

  static String sensorExpr(SensorKind k) => switch (k) {
        SensorKind.distance => 'sensor.GetHCSR04Data(${M5Ports.distance})',
        SensorKind.tiltX => 'sensor.GetTiltAxis(${M5Ports.tilt}, 0)',
        SensorKind.tiltY => 'sensor.GetTiltAxis(${M5Ports.tilt}, 1)',
        SensorKind.color => 'sensor.GetColorSensor(${M5Ports.color}, 4)',
        SensorKind.touchLeft => 'rcu.GetRcuButton(1, 1)',
        SensorKind.touchRight => 'rcu.GetRcuButton(2, 1)',
        SensorKind.touchExt => '_rk_touch(${M5Ports.touch})',
      };

  static String _num(double v) => v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);

  String condition(Block b) {
    final e = '_rk_read(lambda: ${sensorExpr(b.sensor)})';
    if (isTouch(b.sensor)) return b.value > 0 ? '$e > 0' : 'not ($e > 0)';
    return switch (b.cmp) {
      Cmp.less => '$e < ${_num(b.value)}',
      Cmp.greater => '$e > ${_num(b.value)}',
      Cmp.equal => 'abs($e - ${_num(b.value)}) < 0.5',
    };
  }

  String _motors(double left, double right) {
    final (m1, m2) = cfg.toPorts(left, right);
    return '_rk_motors($m1, $m2)';
  }

  String _cmd(RobotCommand c, double speed) => switch (c) {
        RobotCommand.forward => _motors(speed, speed), // speed עובר דרך toPorts → מהירות מלאה
        RobotCommand.backward => _motors(-speed, -speed),
        RobotCommand.turnLeft => _motors(-speed, speed),
        RobotCommand.turnRight => _motors(speed, -speed),
        RobotCommand.stop => '_rk_stop()',
      };

  /// צעדים של פעולה/כרטיס. פנייה עם זווית → פנייה מדויקת; השאר לפי זמן.
  void _emitSteps(List<CardStep> steps, String pad, StringBuffer out) {
    for (final st in steps) {
      final turn = st.cmd == RobotCommand.turnLeft || st.cmd == RobotCommand.turnRight;
      if (turn && st.deg != null) {
        out.writeln('$pad${M5Motion.turnCall(cfg, (st.cmd == RobotCommand.turnLeft ? -st.deg! : st.deg!).toDouble())}');
        continue;
      }
      out.writeln('$pad${_cmd(st.cmd, st.speed)}');
      out.writeln('${pad}_rk_wait(${(st.ms / 1000).toStringAsFixed(2)})');
    }
  }

  void _emit(List<Block> bs, int depth, StringBuffer out) {
    final pad = '    ' * depth;
    if (bs.isEmpty) {
      out.writeln('${pad}pass');
      return;
    }
    for (final b in bs) {
      switch (b.type) {
        case BlockType.action when blockTurns.containsKey(b.action):
          out.writeln('$pad${M5Motion.turnCall(cfg, blockTurns[b.action]!)}');
        case BlockType.action when b.action == RobotAction.straightSync:
          out.writeln('$pad${M5Motion.driveSecondsCall(cfg, 2)}');
        case BlockType.turnDeg:
          out.writeln('$pad${M5Motion.turnCall(cfg, b.motor == RobotCommand.turnLeft ? -b.value.abs() : b.value.abs())}');
        case BlockType.driveCm:
          out.writeln('$pad${M5Motion.driveCmCall(cfg, b.motor == RobotCommand.backward ? -b.value.abs() : b.value.abs())}');
        case BlockType.waitVoice:
        case BlockType.ifVoice:
          out.writeln('${pad}pass  # קול — רק מהטלפון');
        case BlockType.motorDeg:
          out.writeln('$pad${M5Motion.motorDegCall(cfg, b.times, b.value)}');
        case BlockType.driveSync:
          out.writeln('$pad${M5Motion.driveSecondsCall(cfg, b.seconds, forward: b.motor != RobotCommand.backward)}');
        case BlockType.action when nonStopActions.containsKey(b.action):
          out.writeln('$pad${_cmd(nonStopActions[b.action]!, 1)}');
        case BlockType.action:
          _emitSteps(actionInfo[b.action]!.carSteps, pad, out);
          if (b.action == RobotAction.beep) out.writeln('${pad}rcu.SetInSound(1047, 200)');
          out.writeln('${pad}_rk_stop()');
        case BlockType.motorOn:
          out.writeln('$pad${_cmd(b.motor, 1)}');
        case BlockType.stop:
          out.writeln('${pad}_rk_stop()');
        case BlockType.led:
          out.writeln('${pad}_rk_led(${b.led})');
        case BlockType.beep:
          out.writeln('${pad}rcu.SetInSound(1047, 200)');
        case BlockType.wait:
          out.writeln('${pad}_rk_wait(${_num(b.seconds.clamp(0, 60).toDouble())})');
        case BlockType.repeat:
          out.writeln('${pad}for _rk_i$depth in range(${b.times.clamp(0, 100)}):');
          out.writeln('$pad    _rk_check()');
          _emit(b.body, depth + 1, out);
        case BlockType.forever:
          out.writeln('${pad}while True:');
          out.writeln('$pad    _rk_check()');
          _emit(b.body, depth + 1, out);
          out.writeln('$pad    _rk_wait(0.02)');
        case BlockType.ifSensor:
          out.writeln('${pad}if ${condition(b)}:');
          _emit(b.body, depth + 1, out);
          if (b.elseBody.isNotEmpty) {
            out.writeln('${pad}else:');
            _emit(b.elseBody, depth + 1, out);
          }
        case BlockType.drawing:
          final d = b.drawing;
          out.writeln(d == null ? '${pad}pass' : '$pad${d.python(b.showSeconds)}');
        case BlockType.melody:
          final m = b.melody;
          if (m == null) {
            out.writeln('${pad}pass');
          } else {
            for (final line in m.pythonLines()) {
              out.writeln('${pad}_rk_check()');
              out.writeln('$pad$line');
            }
          }
        case BlockType.text:
          final ok = !HebrewDisplay.hasHebrew(b.text) || HebrewDisplay.validate(b.text) == null;
          if (!ok || b.text.trim().isEmpty) {
            out.writeln('${pad}pass');
          } else {
            for (final line in HebrewDisplay.autoLines(b.text, scrolling: b.scrolling, seconds: b.showSeconds)) {
              out.writeln('$pad$line');
            }
          }
        case BlockType.waitUntil:
          out.writeln('${pad}while not (${condition(b)}):');
          out.writeln('$pad    _rk_wait(0.05)');
      }
    }
  }

  /// התוכנית המלאה לשליחה לבקר.
  String compile(List<Block> program) {
    final body = StringBuffer();
    _emit(program, 1, body);
    return _wrap(body);
  }

  /// תוכנית של כרטיס (ריבוע, פרסה, ריקוד…) — רצה כולה בבקר, כדי שהתזמון והזוויות יהיו נכונים.
  String compileSteps(List<CardStep> steps, {bool beep = false}) {
    final body = StringBuffer();
    if (beep) body.writeln('    rcu.SetInSound(1047, 200)');
    _emitSteps(steps, '    ', body);
    return _wrap(body);
  }

  String _wrap(StringBuffer body) {
    return '''import rcu
import motor
try:
    import sensor
except ImportError:
    sensor = None
_rk_ms = [0]
def _rk_check():
    if _rk_ms[0] > ${maxSeconds * 1000}:
        raise KeyboardInterrupt()
def _rk_wait(s):
    n = int(s * 20)
    for _rk_i in range(n):
        rcu.SetWaitForTime(0.05)
        _rk_ms[0] += 50
        _rk_check()
    r = s - n * 0.05
    if r > 0.001:
        rcu.SetWaitForTime(r)
        _rk_ms[0] += int(r * 1000)
def _rk_motors(a, b):
    motor.SetMotor(1, a)
    motor.SetMotor(2, b)
def _rk_stop():
    motor.SetMotorStop(1)
    motor.SetMotorStop(2)
def _rk_led(c):
    if sensor:
        sensor.SetFullColorLed(${M5Ports.led}, c)
${M5Repl.touchHelper}${M5Motion.helpersFor(body.toString())}def _rk_read(f):
    try:
        v = f()
        return v if isinstance(v, (int, float)) else (1 if v else 0)
    except Exception:
        return -1
try:
$body
finally:
    _rk_stop()
''';
  }
}
