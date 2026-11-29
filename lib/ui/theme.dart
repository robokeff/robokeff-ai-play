import 'package:flutter/material.dart';

class RK {
  static const night = Color(0xFF0B1530);
  static const navy = Color(0xFF14213D);
  static const navy2 = Color(0xFF1C2C55);
  static const blue = Color(0xFF2457F5);
  static const orange = Color(0xFFFFB347);
  static const sky = Color(0xFF7DD3FC);
  static const green = Color(0xFF4ADE80);
  static const red = Color(0xFFD7263D);
  static const muted = Color(0xFFB8C3E6);
  static const cream = Color(0xFFFFF9F0);
  static const playerColors = [0xFF2457F5, 0xFFF08A00, 0xFF1F8A5B, 0xFFC0306A, 0xFF7C3AED, 0xFF0891B2];
}

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, brightness: Brightness.dark, colorSchemeSeed: RK.blue);
  return base.copyWith(
    scaffoldBackgroundColor: RK.night,
    appBarTheme: const AppBarTheme(backgroundColor: RK.night, foregroundColor: Colors.white, centerTitle: true),
    textTheme: base.textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
  );
}

/// ראש רובוט קטן — האווטאר של כל שחקן.
class RobotAvatar extends StatelessWidget {
  final Color color;
  final double size;
  final Color eyes;
  const RobotAvatar({super.key, required this.color, this.size = 76, this.eyes = RK.sky});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(size * 0.32)),
      alignment: Alignment.center,
      child: Container(
        width: size * 0.7,
        height: size * 0.4,
        decoration: BoxDecoration(color: RK.night, borderRadius: BorderRadius.circular(size * 0.2)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            for (var i = 0; i < 2; i++)
              Container(width: size * 0.13, height: size * 0.13, decoration: BoxDecoration(color: eyes, shape: BoxShape.circle)),
          ],
        ),
      ),
    );
  }
}
