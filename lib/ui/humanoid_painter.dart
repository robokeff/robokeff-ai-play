import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../robot_transport/humanoid.dart';
import '../vision/camera_rules.dart';
import 'theme.dart';

/// מצייר את דמות האדם-רובוט בזירה, עם רצפה וכוכב לאיסוף.
class HumanoidPainter extends CustomPainter {
  final Humanoid h;
  final double starX;
  final Color body;
  final BallInfo? ball;
  final bool mirrored;
  HumanoidPainter(this.h, this.starX, {this.body = RK.blueFixed, this.ball, this.mirrored = true});

  @override
  void paint(Canvas canvas, Size size) {
    final floorY = size.height * 0.86;
    // נקודות רקע
    final dot = Paint()..color = const Color(0xFFE3D6C3);
    for (var x = 12.0; x < size.width; x += 22) {
      for (var y = 12.0; y < floorY - 10; y += 22) {
        canvas.drawCircle(Offset(x, y), 1.5, dot);
      }
    }
    // רצפה + קצוות
    canvas.drawRect(Rect.fromLTWH(0, floorY, size.width, size.height - floorY), Paint()..color = const Color(0xFFE9DCC8));
    final edge = Paint()
      ..color = const Color(0xFFF08A00)
      ..strokeWidth = 3;
    for (final ex in [Humanoid.minX, Humanoid.maxX]) {
      canvas.drawLine(Offset(ex * size.width, floorY - 8), Offset(ex * size.width, floorY + 8), edge);
    }
    // כוכב
    _star(canvas, Offset(starX * size.width, floorY - size.height * 0.09), size.height * 0.06);
    // הכדור שהמצלמה רואה — על הרצפה, באותו צבע ובאותו צד
    final bl = ball;
    if (bl != null) {
      final cx = (mirrored ? 1 - bl.cx : bl.cx) * size.width;
      final rad = size.height * (0.04 + (bl.area * 0.3).clamp(0.0, 0.05));
      final c = Offset(cx, floorY - rad);
      canvas.drawOval(Rect.fromCenter(center: Offset(cx, floorY + 2), width: rad * 2, height: rad * 0.5), Paint()..color = const Color(0x33000000));
      canvas.drawCircle(c, rad, Paint()..color = Color(bl.argb));
      canvas.drawCircle(c - Offset(rad * 0.35, rad * 0.35), rad * 0.3, Paint()..color = const Color(0x66FFFFFF));
    }

    final unit = size.height / 10; // גובה הדמות ~5.6 יחידות
    final cx = h.x * size.width;
    final baseY = floorY - h.jumpY * unit * 1.6;

    canvas.save();
    canvas.translate(cx, baseY);
    canvas.scale(math.cos(h.spinAngle).abs() < 0.15 ? 0.15 : math.cos(h.spinAngle), 1);

    final limb = Paint()
      ..color = RK.navyFixed
      ..strokeWidth = unit * 0.38
      ..strokeCap = StrokeCap.round;

    // רגליים
    final hip = Offset(0, -unit * 2.2);
    for (final side in [-1.0, 1.0]) {
      final a = side * 0.35 * math.sin(h.legPhase);
      final knee = hip + Offset(side * unit * 0.35 + math.sin(a) * unit * 1.1, unit * 1.1 * math.cos(a));
      final foot = knee + Offset(math.sin(a * 0.5) * unit * 1.0, unit * 1.05);
      canvas.drawLine(hip + Offset(side * unit * 0.35, 0), knee, limb);
      canvas.drawLine(knee, foot, limb);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: foot + Offset(h.facing * unit * 0.2, 0), width: unit * 0.8, height: unit * 0.3), Radius.circular(unit * 0.15)),
          Paint()..color = RK.navyFixed);
    }

    // גוף
    final torso = RRect.fromRectAndRadius(Rect.fromLTWH(-unit * 0.9, -unit * 4.4, unit * 1.8, unit * 2.4), Radius.circular(unit * 0.5));
    canvas.drawRRect(torso, Paint()..color = body);
    canvas.drawCircle(Offset(0, -unit * 3.4), unit * 0.25, Paint()..color = const Color(0xFFFFB347));

    // ידיים: 0 = למטה, π = למעלה
    final shoulderL = Offset(-unit * 0.9, -unit * 4.1), shoulderR = Offset(unit * 0.9, -unit * 4.1);
    Offset arm(Offset s, double ang, double side) => s + Offset(side * math.sin(ang) * unit * 1.9, math.cos(ang) * unit * 1.9);
    final handL = arm(shoulderL, h.armL, -1), handR = arm(shoulderR, h.armR, 1);
    final armPaint = Paint()
      ..color = body
      ..strokeWidth = unit * 0.36
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(shoulderL, handL, armPaint);
    canvas.drawLine(shoulderR, handR, armPaint);
    final hand = Paint()..color = const Color(0xFFFFB347);
    canvas.drawCircle(handL, unit * 0.28, hand);
    canvas.drawCircle(handR, unit * 0.28, hand);

    // ראש
    canvas.save();
    canvas.translate(0, -unit * 4.6);
    canvas.rotate(h.head);
    final headRect = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, -unit * 0.9), width: unit * 2.0, height: unit * 1.6), Radius.circular(unit * 0.5));
    canvas.drawRRect(headRect, Paint()..color = body);
    final visor = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(h.facing * unit * 0.12, -unit * 0.95), width: unit * 1.5, height: unit * 0.8), Radius.circular(unit * 0.35));
    canvas.drawRRect(visor, Paint()..color = RK.nightFixed);
    final eye = Paint()..color = RK.sky;
    canvas.drawCircle(Offset(h.facing * unit * 0.12 - unit * 0.35, -unit * 0.95), unit * 0.14, eye);
    canvas.drawCircle(Offset(h.facing * unit * 0.12 + unit * 0.35, -unit * 0.95), unit * 0.14, eye);
    canvas.drawLine(Offset(0, -unit * 1.7), Offset(0, -unit * 2.1), Paint()
      ..color = const Color(0xFFFFB347)
      ..strokeWidth = unit * 0.12);
    canvas.drawCircle(Offset(0, -unit * 2.15), unit * 0.16, Paint()..color = const Color(0xFFFFB347));
    canvas.restore();

    canvas.restore();
  }

  void _star(Canvas c, Offset s, double r) {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final rr = i.isEven ? r : r * 0.45;
      final a = -math.pi / 2 + i * math.pi / 5;
      final q = s + Offset(math.cos(a) * rr, math.sin(a) * rr);
      if (i == 0) {
        p.moveTo(q.dx, q.dy);
      } else {
        p.lineTo(q.dx, q.dy);
      }
    }
    c.drawPath(p..close(), Paint()..color = const Color(0xFFF08A00));
  }

  @override
  bool shouldRepaint(covariant HumanoidPainter old) => true;
}
