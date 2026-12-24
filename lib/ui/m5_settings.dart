import 'package:flutter/material.dart';

import '../m5_protocol/m5_repl.dart';
import '../main.dart';
import 'theme.dart';

/// הגדרות נסיעה של רובוט M5 — לכל המשתמשים (לא רק למנהל).
class M5DriveSettings extends StatefulWidget {
  final VoidCallback? onChanged;
  const M5DriveSettings({super.key, this.onChanged});
  @override
  State<M5DriveSettings> createState() => _M5DriveSettingsState();
}

class _M5DriveSettingsState extends State<M5DriveSettings> {
  void _changed() {
    app.saveM5();
    setState(() {});
    widget.onChanged?.call();
  }

  Future<void> _toggleMotion(bool v) async {
    if (v) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('להפעיל את הרובוט האמיתי?'),
          content: const Text('• בפעם הראשונה — הרימו את הרובוט כך שהגלגלים באוויר\n'
              '• ודאו שיש מקום פנוי סביב הרובוט\n'
              '• הכפתור האדום "עצור!" עוצר מיד'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('להפעיל')),
          ],
        ),
      );
      if (ok != true) return;
    }
    app.m5.motionEnabled = v;
    setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final cfg = app.m5.config;
    return Card(
      child: Column(children: [
        SwitchListTile(
          title: const Text('הרובוט האמיתי זז', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(app.m5.motionEnabled ? 'פועל — הרובוט ייסע לפי הפקודות' : 'כבוי — רק הרובוט במסך זז', style: TextStyle(color: RK.muted)),
          value: app.m5.motionEnabled,
          onChanged: _toggleMotion,
        ),
        M5SpeedSlider(onChanged: widget.onChanged),
        StatefulBuilder(
          builder: (context, set) {
            final cfg = app.m5.config;
            return ListTile(
              leading: const Icon(Icons.rotate_right),
              title: Text('מהירות פנייה: ${cfg.turnPower}'),
              subtitle: Slider(
                min: 30,
                max: 100,
                divisions: 14,
                label: '${cfg.turnPower}',
                value: cfg.turnPower.toDouble().clamp(30, 100),
                onChanged: (v) => set(() => cfg.turnPower = v.round()),
                onChangeEnd: (_) {
                  app.saveM5();
                  widget.onChanged?.call();
                },
              ),
            );
          },
        ),
        // כיוונים — חלים על הכול: שלט, מחוות, קול, בלוקים ופניות במעלות
        SwitchListTile(
          title: const Text('קדימה ↔ אחורה הפוכים'),
          subtitle: Text('אם "קדימה" נוסע אחורה — מדליקים כאן', style: TextStyle(color: RK.muted, fontSize: 13)),
          value: cfg.invertLeft,
          onChanged: (_) {
            cfg.invertLeft = !cfg.invertLeft;
            cfg.invertRight = !cfg.invertRight;
            _changed();
          },
        ),
        SwitchListTile(
          title: const Text('ימינה ↔ שמאלה הפוכים'),
          subtitle: Text('אם "ימינה" מסובב שמאלה — מדליקים כאן (קדימה לא משתנה)', style: TextStyle(color: RK.muted, fontSize: 13)),
          value: cfg.swapTurns,
          onChanged: (v) {
            cfg.swapTurns = v;
            _changed();
          },
        ),
        if (app.m5.isConnected)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(children: [
              Text('בדיקת כיוונים: מניחים את הרובוט על הרצפה. קדימה/אחורה חצי שנייה · פניות 90°', style: TextStyle(color: RK.muted, fontSize: 13)),
              const SizedBox(height: 6),
              Row(children: [
                for (final (icon, label, f) in [
                  (Icons.arrow_upward, 'קדימה', () => app.m5.drive(1, maxDuration: const Duration(milliseconds: 600))),
                  (Icons.arrow_downward, 'אחורה', () => app.m5.drive(-1, maxDuration: const Duration(milliseconds: 600))),
                  (Icons.turn_left, 'שמאלה 90°', () => app.m5.turnDegrees(-90)),
                  (Icons.turn_right, 'ימינה 90°', () => app.m5.turnDegrees(90)),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 10)),
                        onPressed: () => f().then((_) {
                          if (mounted) setState(() {});
                        }).catchError((Object e) {
                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('הרובוט לא ביצע: $e')));
                        }),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [Icon(icon), Text(label, style: const TextStyle(fontSize: 12))]),
                      ),
                    ),
                  ),
              ]),
              TurnCalibrator(onChanged: _changed),
            ]),
          ),
        _PortsTile(onChanged: widget.onChanged),
        _GeometryTile(onChanged: _changed),
        ExpansionTile(
          title: const Text('הגדרות מתקדמות'),
          children: [
            SwitchListTile(
              title: const Text('מנועים מנוגדים (מורכבים במראה)'),
              subtitle: Text('ברובוט M5 הרגיל זה מופעל', style: TextStyle(color: RK.muted, fontSize: 13)),
              value: cfg.invertRight != cfg.invertLeft,
              onChanged: (v) {
                cfg.invertLeft = false;
                cfg.invertRight = v;
                _changed();
              },
            ),
            SwitchListTile(
              title: const Text('גלגל שמאל מחובר ל-M2'),
              value: cfg.leftPort == 2,
              onChanged: (v) {
                cfg.leftPort = v ? 2 : 1;
                _changed();
              },
            ),
            SwitchListTile(
              title: const Text('להפוך כיוון גלגל שמאל'),
              value: cfg.invertLeft,
              onChanged: (v) {
                cfg.invertLeft = v;
                _changed();
              },
            ),
            SwitchListTile(
              title: const Text('להפוך כיוון גלגל ימין'),
              value: cfg.invertRight,
              onChanged: (v) {
                cfg.invertRight = v;
                _changed();
              },
            ),
          ],
        ),
      ]),
    );
  }
}

/// סרגל מהירות — מופיע גם במסך המשחק כשמשחקים עם הרובוט.
class M5SpeedSlider extends StatefulWidget {
  final bool compact;
  final VoidCallback? onChanged;
  const M5SpeedSlider({super.key, this.compact = false, this.onChanged});
  @override
  State<M5SpeedSlider> createState() => _M5SpeedSliderState();
}

class _M5SpeedSliderState extends State<M5SpeedSlider> {
  static String label(int s) => s <= 35 ? 'לאט' : (s <= 65 ? 'רגיל' : 'מהר');

  @override
  Widget build(BuildContext context) {
    final cfg = app.m5.config;
    final slider = Slider(
      min: 15,
      max: 100,
      divisions: 17,
      label: '${cfg.speed}',
      value: cfg.speed.toDouble().clamp(15, 100),
      onChanged: (v) => setState(() => cfg.speed = v.round()),
      onChangeEnd: (_) {
        app.saveM5();
        widget.onChanged?.call();
      },
    );
    if (widget.compact) {
      return Row(children: [
        const Icon(Icons.speed, size: 20),
        const SizedBox(width: 6),
        Text('מהירות: ${label(cfg.speed)}', style: const TextStyle(fontWeight: FontWeight.w600)),
        Expanded(child: slider),
      ]);
    }
    return ListTile(
      leading: const Icon(Icons.speed),
      title: Text('מהירות: ${cfg.speed} · ${label(cfg.speed)}'),
      subtitle: slider,
    );
  }
}


/// לאן מחברים כל חיישן בבקר: P1, P2 או P3. נשמר ומשמש בכל מקום (בדיקות, בלוקים, נורה).
class _PortsTile extends StatefulWidget {
  final VoidCallback? onChanged;
  const _PortsTile({this.onChanged});
  @override
  State<_PortsTile> createState() => _PortsTileState();
}

class _PortsTileState extends State<_PortsTile> {
  Widget _row(String icon, String name, int value, void Function(int) set) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(icon, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Expanded(child: Text(name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
          SegmentedButton<int>(
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [for (final p in M5Ports.ports) ButtonSegment(value: p, label: Text('P$p'))],
            selected: {value},
            onSelectionChanged: (v) async {
              set(v.first);
              await app.savePorts();
              setState(() {});
              widget.onChanged?.call(); // מעדכן גם את תוויות החיישנים במסך
            },
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => ExpansionTile(
        initiallyExpanded: true,
        title: const Text('לאן מחוברים החיישנים', style: TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
            'מרחק P${M5Ports.distance} · הטיה P${M5Ports.tilt} · צבע P${M5Ports.color} · נורה P${M5Ports.led} · מגע P${M5Ports.touch}',
            style: TextStyle(color: RK.muted, fontSize: 13)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        children: [
          Text('בוחרים את היציאה בבקר שאליה מחובר כל רכיב. זה משנה — אחרת החיישן לא ייקרא.',
              style: TextStyle(color: RK.muted, fontSize: 13)),
          _row('📏', 'חיישן מרחק (אולטרסוני)', M5Ports.distance, (p) => M5Ports.distance = p),
          _row('📐', 'חיישן הטיה', M5Ports.tilt, (p) => M5Ports.tilt = p),
          _row('🎨', 'חיישן צבע', M5Ports.color, (p) => M5Ports.color = p),
          _row('💡', 'נורת LED צבעונית', M5Ports.led, (p) => M5Ports.led = p),
          _row('👆', 'חיישן מגע חיצוני', M5Ports.touch, (p) => M5Ports.touch = p),
        ],
      );
}


/// כיול פנייה בלחיצה אחת: מפנים את הרובוט 90°, מסתכלים כמה הוא באמת פנה, ובוחרים. האפליקציה מתקנת לבד.
class TurnCalibrator extends StatefulWidget {
  final VoidCallback onChanged;
  const TurnCalibrator({super.key, required this.onChanged});
  @override
  State<TurnCalibrator> createState() => _TurnCalibratorState();
}

class _TurnCalibratorState extends State<TurnCalibrator> {
  static const _seen = [20, 45, 60, 75, 90, 120, 150, 180, 270];
  String? _msg;

  void _pick(int deg) {
    final c = app.m5.config;
    final before = c.turnCal;
    c.calibrateTurn(deg.toDouble());
    final String m;
    if (deg == 90) {
      m = 'מצוין! הכיול נשאר ${c.turnCal.toStringAsFixed(2)}';
    } else if (c.turnCal == before) {
      m = 'הכיול כבר בקצה הטווח (${c.turnCal.toStringAsFixed(2)}). בודקים סוללה, ומידות גלגל ורוחב למטה.';
    } else {
      m = 'תוקן: ${before.toStringAsFixed(2)} ← ${c.turnCal.toStringAsFixed(2)}. לוחצים שוב "שמאלה 90°" ובודקים.';
    }
    setState(() => _msg = m);
    widget.onChanged();
  }

  void _reset() {
    app.m5.config.turnCal = 1;
    setState(() => _msg = 'הכיול חזר ל-1.00');
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final byTime = app.m5.turnByTime;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('לחצתם "שמאלה 90°". כמה הרובוט פנה באמת?', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final d in _seen) ActionChip(label: Text(d == 90 ? '90° ✓' : '$d°'), onPressed: () => _pick(d)),
          ActionChip(avatar: const Icon(Icons.restart_alt, size: 18), label: const Text('איפוס'), onPressed: _reset),
        ]),
        if (_msg != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_msg!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        if (byTime != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                byTime
                    ? 'הגלגלים לא מדווחים כמה הסתובבו, לכן הפנייה נמדדת לפי זמן. היא תלויה ברצפה ובסוללה, וכדאי לכייל כשהסוללה טעונה.'
                    : 'הפנייה נמדדת לפי המקודד שבגלגלים.',
                style: TextStyle(color: RK.muted, fontSize: 12)),
          ),
      ]),
    );
  }
}

/// מידות הרובוט לפניות במעלות ולנסיעה למרחק: קוטר גלגל, רוחב בין הגלגלים, כיול.
class _GeometryTile extends StatefulWidget {
  final VoidCallback onChanged;
  const _GeometryTile({required this.onChanged});
  @override
  State<_GeometryTile> createState() => _GeometryTileState();
}

class _GeometryTileState extends State<_GeometryTile> {
  String? _msg;

  Future<void> _test(Future<void> Function() f, String name) async {
    setState(() => _msg = '$name…');
    try {
      await f();
      if (mounted) setState(() => _msg = '$name ✓ — בדקו כמה הרובוט באמת הסתובב/נסע וכוונו את הכיול');
    } catch (e) {
      if (mounted) setState(() => _msg = 'שגיאה: $e');
    }
  }

  Widget _slider(String label, String unit, double v, double min, double max, int div, void Function(double) set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('$label: ${v.toStringAsFixed(unit == '' ? 2 : 1)}$unit', style: const TextStyle(fontWeight: FontWeight.w600)),
          Slider(
            min: min,
            max: max,
            divisions: div,
            value: v.clamp(min, max).toDouble(),
            onChanged: (x) {
              setState(() => set(double.parse(x.toStringAsFixed(2))));
              widget.onChanged();
            },
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final c = app.m5.config;
    return ExpansionTile(
      title: const Text('מידות הרובוט (פנייה במעלות ונסיעה ישרה)', style: TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text('גלגל ${c.wheelCm} ס״מ · רוחב ${c.trackCm} ס״מ · כיול ${c.turnCal.toStringAsFixed(2)}', style: TextStyle(color: RK.muted, fontSize: 13)),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        Text('מודדים בסרגל. רוחב = המרחק בין מרכזי שני הגלגלים. פנייה של 90° = זווית × רוחב ÷ קוטר × כיול (מעלות גלגל).',
            style: TextStyle(color: RK.muted, fontSize: 13)),
        const SizedBox(height: 6),
        _slider('קוטר גלגל', ' ס״מ', c.wheelCm, 3, 12, 90, (v) => c.wheelCm = v),
        _slider('רוחב בין הגלגלים', ' ס״מ', c.trackCm, 5, 30, 50, (v) => c.trackCm = v),
        _slider('כיול פנייה', '', c.turnCal, M5MotorConfig.minTurnCal, M5MotorConfig.maxTurnCal, 114, (v) => c.turnCal = v),
        Text('הרובוט מסתובב פחות מדי? מגדילים את הכיול. יותר מדי? מקטינים.', style: TextStyle(color: RK.muted, fontSize: 12)),
        Text('פנייה ונסיעה מדויקות וסיבוב M1/M2 לפי מעלות — עם מנוע BE-3581 (מקודד). בלי מקודד הפנייה נעשית לפי זמן משוער.',
            style: TextStyle(color: RK.muted, fontSize: 12)),
        Text('לפי המידות: פנייה 90° = ${c.turnMotorDegrees(90).round()}° בכל גלגל · 30 ס״מ = ${c.distanceMotorDegrees(30).round()}° גלגל · תיקון תנופה נלמד: ${c.turnLead.toStringAsFixed(1)}°',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        if (!app.m5.isConnected) Text('כדי לבדוק על הרובוט — מתחברים, והכפתורים יופיעו כאן.', style: TextStyle(color: RK.muted, fontSize: 12)),
        if (app.m5.isConnected) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton(onPressed: () => _test(() => app.m5.turnDegrees(-90), 'שמאלה 90°'), child: const Text('↰ 90°')),
            OutlinedButton(onPressed: () => _test(() => app.m5.turnDegrees(90), 'ימינה 90°'), child: const Text('↱ 90°')),
            OutlinedButton(onPressed: () => _test(() => app.m5.turnDegrees(45), 'ימינה 45°'), child: const Text('↗ 45°')),
            OutlinedButton(onPressed: () => _test(() => app.m5.turnDegrees(-45), 'שמאלה 45°'), child: const Text('↖ 45°')),
            OutlinedButton(onPressed: () => _test(() => app.m5.turnDegrees(180), 'סיבוב 180°'), child: const Text('↻ 180°')),
            OutlinedButton(onPressed: () => _test(() => app.m5.turnDegrees(360), 'סיבוב שלם 360°'), child: const Text('⟳ 360°')),
            OutlinedButton(onPressed: () => _test(() => app.m5.driveCm(30), 'ישר 30 ס״מ'), child: const Text('🎯 ישר 30 ס״מ')),
            OutlinedButton(onPressed: () => _test(() => app.m5.driveCm(-30), 'אחורה 30 ס״מ'), child: const Text('🎯 אחורה 30 ס״מ')),
            OutlinedButton(onPressed: () => _test(() => app.m5.motorDegrees(1, 360), 'M1 סיבוב 360°'), child: const Text('⚙️ M1 360°')),
            OutlinedButton(onPressed: () => _test(() => app.m5.motorDegrees(2, 360), 'M2 סיבוב 360°'), child: const Text('⚙️ M2 360°')),
          ]),
          if (_msg != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_msg!, style: const TextStyle(fontSize: 13))),
        ],
      ],
    );
  }
}
