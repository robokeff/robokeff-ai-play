import 'dart:async';

import 'package:robokeff_ai_play/robot_transport/m5_ble_controller.dart';

/// בקר M5 מדומה ברמת הבייטים: raw REPL (Ctrl-A/C/D), "מריץ" כל תוכנית ורושם מה הרובוט עשה.
/// ההנחה: הגדרות ברירת המחדל (מנועים מנוגדים, גלגל 6, רוחב 12 → 90° = 180° גלגל).
class FakeM5 {
  final M5BleController m5;
  final log = <String>[];
  final programs = <String>[];
  int turnMs = 50;
  bool turnInMemory = false; // פונקציית הפנייה נשארת בזיכרון הבקר עד שמאתחלים אותו
  String turnOutput = '';
  final _buf = <int>[];
  Timer? _running;
  bool _moving = false;

  FakeM5(this.m5) {
    m5.attachTestWire(_onBytes);
  }

  void _reply(String s) => Timer.run(() => m5.testReceive(s.codeUnits));

  void _onBytes(List<int> bytes) {
    for (final b in bytes) {
      switch (b) {
        case 0x03:
          _buf.clear();
          if (_running != null) {
            _running!.cancel();
            _running = null;
            if (_moving) log.add('interrupted');
            _reply('\x04Traceback: KeyboardInterrupt\r\n\x04>');
          }
        case 0x01:
          _buf.clear();
          _reply('raw REPL; CTRL-B to exit\r\n>');
        case 0x02 || 0x0d:
          _buf.clear();
        case 0x04:
          _run(String.fromCharCodes(_buf));
          _buf.clear();
        default:
          _buf.add(b);
      }
    }
  }

  void _run(String code) {
    programs.add(code);
    if (code.contains('RKNEED') && !turnInMemory) {
      _reply('OKRKNEED\r\n\x04\x04>');
      return;
    }
    if (code.contains('\n_rkv=')) turnInMemory = true;
    final what = describe(code);
    log.addAll(what);
    _reply('OK');
    _moving = what.isNotEmpty;
    final turn = what.any((w) => w.startsWith('turn'));
    final wait = RegExp(r'SetWaitForTime\((\d+\.\d+)\)\n    motor').firstMatch(code);
    final ms = turn ? turnMs : (wait != null ? (double.parse(wait.group(1)!) * 1000).round() : 10);
    _running = Timer(Duration(milliseconds: ms), () {
      _running = null;
      if (what.isNotEmpty) log.add('done');
      _reply('${turn ? turnOutput : ''}\x04\x04>');
    });
  }

  void dispose() => _running?.cancel();

  /// מה התוכנית גורמת לרובוט לעשות, לפי הסדר.
  static List<String> describe(String code) {
    final out = <String>[];
    void motors(int a, int b) => out.add(switch ((a.sign, b.sign)) {
          (1, -1) => 'drive forward',
          (-1, 1) => 'drive back',
          (1, 1) => 'spin right',
          (-1, -1) => 'spin left',
          _ => 'motors $a $b',
        });
    for (final line in code.split('\n')) {
      final l = line.trim();
      final t = RegExp(r'^_rk_turn\((-?1), (-?1), \d+, ([\d.]+),').firstMatch(l);
      if (t != null) out.add('turn ${t.group(1) == '1' ? 'right' : 'left'} ${(double.parse(t.group(3)!) / 2).round()}');
      final m = RegExp(r'^_rk_motors\((-?\d+), (-?\d+)\)').firstMatch(l);
      if (m != null) motors(int.parse(m.group(1)!), int.parse(m.group(2)!));
      final s = RegExp(r'^_rk_sync\((-?1), (-?1)').firstMatch(l);
      if (s != null) motors(int.parse(s.group(1)!), int.parse(s.group(2)!));
    }
    final a = RegExp(r'^motor\.SetMotor\(1, (-?\d+)\)\nmotor\.SetMotor\(2, (-?\d+)\)', multiLine: true).firstMatch(code);
    if (a != null) motors(int.parse(a.group(1)!), int.parse(a.group(2)!));
    if (code.contains('rcu.SetRcuStop()')) out.add('stop');
    if (code.contains('rcu.SetInSound(')) out.add('beep');
    return out;
  }
}
