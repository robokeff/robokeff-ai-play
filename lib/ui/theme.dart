import 'package:flutter/material.dart';

class RK {
  /// עיצוב בהיר או כהה — נקבע במתג ונשמר במכשיר.
  static bool light = false;

  // צבעי מותג קבועים (לא משתנים עם העיצוב)
  static const nightFixed = Color(0xFF0B1530);
  static const navyFixed = Color(0xFF14213D);
  static const blueFixed = Color(0xFF2457F5);
  static const blue = blueFixed;
  static const orange = Color(0xFFFFB347);
  static const sky = Color(0xFF7DD3FC);
  static const green = Color(0xFF4ADE80);
  static const red = Color(0xFFD7263D);
  static const cream = Color(0xFFFFF9F0);
  static const playerColors = [0xFF2457F5, 0xFFF08A00, 0xFF1F8A5B, 0xFFC0306A, 0xFF7C3AED, 0xFF0891B2];

  // צבעים שמשתנים לפי העיצוב
  static Color get night => light ? const Color(0xFFF4F6FB) : nightFixed; // רקע
  static Color get navy => light ? Colors.white : navyFixed; // כרטיסים
  static Color get navy2 => light ? const Color(0xFFE3E9F6) : const Color(0xFF1C2C55);
  static Color get muted => light ? const Color(0xFF4A5578) : const Color(0xFFB8C3E6);
  static Color get text => light ? navyFixed : Colors.white;
  static Color get warnBg => light ? const Color(0xFFFFF1DC) : const Color(0xFF5C2A00);
  static Color get okBg => light ? const Color(0xFFDDF5E7) : const Color(0xFF173A2A);
  static Color get accentText => light ? const Color(0xFFB45309) : orange; // כתום קריא על בהיר
  static Color textA(double a) => text.withValues(alpha: a);
}

ThemeData buildTheme() {
  final base = ThemeData(useMaterial3: true, brightness: RK.light ? Brightness.light : Brightness.dark, colorSchemeSeed: RK.blue);
  return base.copyWith(
    scaffoldBackgroundColor: RK.night,
    appBarTheme: AppBarTheme(backgroundColor: RK.night, foregroundColor: RK.text, centerTitle: true),
    cardTheme: CardThemeData(color: RK.navy, elevation: RK.light ? 1 : 0),
    // שבבים קטנים ורספונסיביים (בכללים יש הרבה פעולות)
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    chipTheme: ChipThemeData(
      labelStyle: TextStyle(fontSize: 13, color: RK.text),
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      visualDensity: VisualDensity.compact,
    ),
    textTheme: base.textTheme.apply(bodyColor: RK.text, displayColor: RK.text),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
  );
}

/// מרענן את כל המסכים הפתוחים אחרי החלפת עיצוב.
void rebuildAll(BuildContext context) {
  void mark(Element e) {
    e.markNeedsBuild();
    e.visitChildren(mark);
  }

  (context as Element).visitChildren(mark);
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
        decoration: BoxDecoration(color: RK.nightFixed, borderRadius: BorderRadius.circular(size * 0.2)),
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
