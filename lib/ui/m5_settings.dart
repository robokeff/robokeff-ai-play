import 'package:flutter/material.dart';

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
