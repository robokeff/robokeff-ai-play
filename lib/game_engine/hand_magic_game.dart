import 'dart:math' as math;

import '../robot_transport/robot_controller.dart';

/// "קסם הידיים": אוספים כוכבים בזירה עם הרובוט הווירטואלי.
class HandMagicGame {
  final VirtualRobot robot;
  final math.Random _rnd;
  int score = 0;
  int bumps = 0;
  int level = 1;
  late math.Point<double> star;
  static const pickRadius = 0.07;

  HandMagicGame(this.robot, {int? seed}) : _rnd = math.Random(seed) {
    _placeStar();
  }

  int get starsToNextLevel => level * 3;

  void _placeStar() {
    math.Point<double> p;
    do {
      p = math.Point(0.12 + _rnd.nextDouble() * 0.76, 0.12 + _rnd.nextDouble() * 0.76);
    } while (p.distanceTo(math.Point(robot.x, robot.y)) < 0.25);
    star = p;
  }

  /// מחזיר אירוע אם קרה משהו מעניין (לצליל/הודעה).
  String? update(Duration dt) {
    final bumped = robot.step(dt);
    if (bumped) {
      // מסתובב חצי סיבוב וממשיך פנימה — לא נתקע בקיר
      // פונה אל מרכז הזירה (ובנסיעה אחורה — הגב למרכז) ונדחף פנימה, כדי שלא ייתקע בפינה
      bumps++;
      final toCenter = math.atan2(0.5 - robot.x, -(0.5 - robot.y));
      robot.heading = robot.speed < 0 ? toCenter + math.pi : toCenter;
      robot.x += (0.5 - robot.x) * 0.12;
      robot.y += (0.5 - robot.y) * 0.12;
      return 'bump';
    }
    if (star.distanceTo(math.Point(robot.x, robot.y)) < pickRadius) {
      score++;
      _placeStar();
      if (score >= starsToNextLevel) {
        level++;
        return 'level';
      }
      return 'star';
    }
    return null;
  }

  void restart() {
    score = 0;
    bumps = 0;
    level = 1;
    robot.reset();
    _placeStar();
  }
}
