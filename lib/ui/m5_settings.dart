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
        SwitchListTile(
          title: const Text('מנועים מנוגדים (קדימה = M1 ו-M2 הפוכים)'),
          subtitle: Text('ברובוט M5 הרגיל זה מופעל', style: TextStyle(color: RK.muted, fontSize: 13)),
          value: cfg.invertRight != cfg.invertLeft,
          onChanged: (v) {
            cfg.invertLeft = false;
            cfg.invertRight = v;
            _changed();
          },
        ),
        SwitchListTile(
          title: const Text('פניות הפוכות (ימינה ↔ שמאלה)'),
          subtitle: Text('אם "ימינה" מסובב את הרובוט שמאלה — מדליקים כאן', style: TextStyle(color: RK.muted, fontSize: 13)),
          value: cfg.leftPort == 2,
          onChanged: (v) {
            cfg.leftPort = v ? 2 : 1;
            _changed();
          },
        ),
        if (app.m5.isConnected)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => app.m5.turn(-1, maxDuration: const Duration(milliseconds: 700)).catchError((_) {}),
                  icon: const Icon(Icons.turn_left),
                  label: const Text('בדיקה: שמאלה'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => app.m5.turn(1, maxDuration: const Duration(milliseconds: 700)).catchError((_) {}),
                  icon: const Icon(Icons.turn_right),
                  label: const Text('בדיקה: ימינה'),
                ),
              ),
            ]),
          ),
        _PortsTile(onChanged: widget.onChanged),
        ExpansionTile(
          title: const Text('הגדרות מתקדמות'),
          children: [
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
