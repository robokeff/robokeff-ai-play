import 'dart:async';

import 'package:flutter/material.dart';

import '../main.dart';
import 'theme.dart';

/// סוגי סוללה נפוצים לרובוט — טווח מתח מ"ריקה" ל"מלאה".
const batteryTypes = {
  'li2s': ('ליתיום 2 תאים (6.4–8.4V)', 6.4, 8.4),
  'aa4': ('4 סוללות AA (4.4–6.0V)', 4.4, 6.0),
  'li1s': ('ליתיום תא אחד (3.3–4.2V)', 3.3, 4.2),
  'aa6': ('6 סוללות AA (6.6–9.0V)', 6.6, 9.0),
};

int batteryPercent(double volts, String type) {
  final t = batteryTypes[type] ?? batteryTypes['li2s']!;
  return (((volts - t.$2) / (t.$3 - t.$2)) * 100).clamp(0, 100).round();
}

Color batteryColor(int p) => p >= 50 ? const Color(0xFF22C55E) : (p >= 20 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444));

IconData batteryIcon(int p) => p >= 90
    ? Icons.battery_full
    : p >= 70
        ? Icons.battery_6_bar
        : p >= 50
            ? Icons.battery_4_bar
            : p >= 30
                ? Icons.battery_3_bar
                : p >= 15
                    ? Icons.battery_2_bar
                    : Icons.battery_alert;

/// אייקון סוללת הרובוט עם אחוזים. נקרא מהבקר כשהוא לא בתנועה (כל 90 שניות). לחיצה = קריאה עכשיו.
class BatteryBadge extends StatefulWidget {
  const BatteryBadge({super.key});
  @override
  State<BatteryBadge> createState() => _BatteryBadgeState();
}

class _BatteryBadgeState extends State<BatteryBadge> {
  Timer? _t;
  bool _reading = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 90), (_) => _read(auto: true));
    if (app.m5.batteryAt == null || DateTime.now().difference(app.m5.batteryAt!) > const Duration(minutes: 2)) {
      Future.delayed(const Duration(seconds: 2), () => _read(auto: true));
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _read({bool auto = false}) async {
    if (_reading || !app.m5.isConnected) return;
    // קריאה קוטעת תוכנית שרצה בבקר — אוטומטית רק כשהרובוט לא זז
    if (auto && DateTime.now().difference(app.m5.lastMotion) < const Duration(seconds: 8)) return;
    _reading = true;
    try {
      await app.m5.readBattery();
    } catch (_) {}
    _reading = false;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!app.m5.isConnected) return const SizedBox.shrink();
    final v = app.m5.batteryVolts;
    final p = v == null ? null : batteryPercent(v, app.batteryType);
    return Tooltip(
      message: v == null ? 'סוללת הרובוט — לחצו לבדיקה' : 'סוללת הרובוט: ${v.toStringAsFixed(2)}V',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _read(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(p == null ? Icons.battery_unknown : batteryIcon(p), color: p == null ? RK.muted : batteryColor(p), size: 22),
            Text(_reading ? '…' : (p == null ? '?' : '$p%'),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: p == null ? RK.muted : batteryColor(p))),
          ]),
        ),
      ),
    );
  }
}

/// הגדרות + בדיקת מתח סוללה (במסך החיבור).
class BatteryTile extends StatefulWidget {
  const BatteryTile({super.key});
  @override
  State<BatteryTile> createState() => _BatteryTileState();
}

class _BatteryTileState extends State<BatteryTile> {
  String? _msg;

  Future<void> _check() async {
    setState(() => _msg = 'קוראים מתח…');
    try {
      final v = await app.m5.readBattery();
      _msg = v == null
          ? 'הבקר לא מחזיר מתח סוללה (rcu.GetInVotage לא נמצא בגרסה הזו)'
          : 'מתח: ${v.toStringAsFixed(2)}V · ${batteryPercent(v, app.batteryType)}%';
    } catch (e) {
      _msg = 'שגיאה: $e';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final v = app.m5.batteryVolts;
    return ExpansionTile(
      leading: const Icon(Icons.battery_charging_full),
      title: const Text('סוללת הרובוט', style: TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
          v == null ? 'עוד לא נבדקה' : '${v.toStringAsFixed(2)}V · ${batteryPercent(v, app.batteryType)}% · ${batteryTypes[app.batteryType]!.$1}',
          style: TextStyle(color: RK.muted, fontSize: 13)),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      children: [
        DropdownButtonFormField<String>(
          initialValue: app.batteryType,
          decoration: const InputDecoration(labelText: 'סוג הסוללה (לחישוב האחוזים)'),
          items: [for (final e in batteryTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value.$1))],
          onChanged: (t) async {
            if (t == null) return;
            await app.setBatteryType(t);
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: app.m5.isConnected ? _check : null,
          icon: const Icon(Icons.bolt),
          label: Text(app.m5.isConnected ? 'בדיקת מתח סוללה' : 'מתחברים לרובוט כדי לבדוק'),
        ),
        if (_msg != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_msg!)),
        Text('הקריאה נעשית כשהרובוט לא זז. מתחת ל-20% כדאי להטעין — המנועים נחלשים והחיבור פחות יציב.',
            style: TextStyle(color: RK.muted, fontSize: 12)),
      ],
    );
  }
}
