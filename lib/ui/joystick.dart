import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'theme.dart';

/// ג'ויסטיק לאגודל. value: x ימינה (+), y קדימה (+), בתוך עיגול היחידה.
class Joystick extends StatefulWidget {
  final double size;
  final void Function(Offset v) onChanged;
  final VoidCallback onReleased;
  const Joystick({super.key, this.size = 180, required this.onChanged, required this.onReleased});
  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  Offset _knob = Offset.zero; // פיקסלים מהמרכז

  void _update(Offset local) {
    final r = widget.size / 2;
    var d = local - Offset(r, r);
    final max = r - 28;
    if (d.distance > max) d = d / d.distance * max;
    setState(() => _knob = d);
    final v = Offset(d.dx / max, -d.dy / max);
    widget.onChanged(v.distance < 0.12 ? Offset.zero : v); // אזור מת באמצע
  }

  void _end() {
    setState(() => _knob = Offset.zero);
    widget.onReleased();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: GestureDetector(
        onPanStart: (d) => _update(d.localPosition),
        onPanUpdate: (d) => _update(d.localPosition),
        onPanEnd: (_) => _end(),
        onPanCancel: _end,
        child: SizedBox(
          width: s,
          height: s,
          child: CustomPaint(painter: _JoyPainter(_knob)),
        ),
      ),
    );
  }
}

class _JoyPainter extends CustomPainter {
  final Offset knob;
  _JoyPainter(this.knob);
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = RK.navy2);
    canvas.drawCircle(c, r - 2, Paint()..color = RK.blue.withValues(alpha: 0.25)..style = PaintingStyle.stroke..strokeWidth = 3);
    final arrow = Paint()..color = RK.muted;
    for (var i = 0; i < 4; i++) {
      final a = i * math.pi / 2 - math.pi / 2;
      final tip = c + Offset(math.cos(a), math.sin(a)) * (r - 12);
      final b1 = c + Offset(math.cos(a - 0.12), math.sin(a - 0.12)) * (r - 26);
      final b2 = c + Offset(math.cos(a + 0.12), math.sin(a + 0.12)) * (r - 26);
      canvas.drawPath(Path()..moveTo(tip.dx, tip.dy)..lineTo(b1.dx, b1.dy)..lineTo(b2.dx, b2.dy)..close(), arrow);
    }
    final k = c + knob;
    canvas.drawCircle(k + const Offset(0, 4), 30, Paint()..color = Colors.black26);
    canvas.drawCircle(k, 30, Paint()..color = RK.orange);
    canvas.drawCircle(k, 18, Paint()..color = Colors.white.withValues(alpha: 0.35));
  }

  @override
  bool shouldRepaint(_JoyPainter o) => o.knob != knob;
}
