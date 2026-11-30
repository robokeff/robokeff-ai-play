import 'dart:async';

import 'package:flutter/material.dart';

import '../m5_protocol/m5_repl.dart';
import '../media/hebrew_display.dart';
import '../main.dart';
import 'theme.dart';

/// בחירת צבע לנורת ה-LED של הרובוט: כל צבעי הפלטה + צבע חופשי.
class M5LedPanel extends StatefulWidget {
  const M5LedPanel({super.key});
  @override
  State<M5LedPanel> createState() => _M5LedPanelState();
}

class _M5LedPanelState extends State<M5LedPanel> {
  double r = 255, g = 120, b = 0, seconds = 3;
  int? selected;
  String? msg;
  bool busy = false;

  Future<void> _run(Future<void> Function() f, String ok) async {
    setState(() {
      busy = true;
      msg = null;
    });
    try {
      await f();
      msg = ok;
    } catch (e) {
      msg = 'שגיאה: $e';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final mix = Color.fromARGB(255, r.round(), g.round(), b.round());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('נורת LED (מודול ביציאה P${M5Ports.led})', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final c in M5Repl.ledPalette)
              Semantics(
                button: true,
                label: c.name,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: busy
                      ? null
                      : () {
                          setState(() => selected = c.code);
                          _run(() => app.m5.setLedCode(c.code), 'הנורה: ${c.name} ✓');
                        },
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Color(c.argb),
                        shape: BoxShape.circle,
                        border: Border.all(color: selected == c.code ? RK.accentText : RK.textA(0.2), width: selected == c.code ? 4 : 1.5),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(c.verified ? c.name : '${c.name}*', style: const TextStyle(fontSize: 13)),
                  ]),
                ),
              ),
          ]),
          const SizedBox(height: 4),
          Text('* ניסיוני — הצבע הזה לא מופיע באתר, בדקו אם הוא נכון', style: TextStyle(fontSize: 12, color: RK.muted)),
          const Divider(height: 24),
          Row(children: [
            const Text('צבע חופשי', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
            Container(width: 34, height: 34, decoration: BoxDecoration(color: mix, shape: BoxShape.circle, border: Border.all(color: RK.textA(0.2)))),
          ]),
          for (final (label, val, col, set) in [
            ('אדום', r, Colors.red, (double v) => r = v),
            ('ירוק', g, Colors.green, (double v) => g = v),
            ('כחול', b, Colors.blue, (double v) => b = v),
          ])
            Row(children: [
              SizedBox(width: 44, child: Text(label)),
              Expanded(child: Slider(min: 0, max: 255, value: val, activeColor: col, onChanged: (v) => setState(() => set(v)))),
              SizedBox(width: 34, child: Text('${val.round()}', textAlign: TextAlign.end)),
            ]),
          Row(children: [
            const SizedBox(width: 44, child: Text('זמן')),
            Expanded(child: Slider(min: 1, max: 10, divisions: 9, value: seconds, label: '${seconds.round()} ש׳', onChanged: (v) => setState(() => seconds = v))),
            SizedBox(width: 34, child: Text('${seconds.round()}ש׳', textAlign: TextAlign.end)),
          ]),
          FilledButton.icon(
            onPressed: busy ? null : () => _run(() => app.m5.setLedMix(r.round(), g.round(), b.round(), seconds: seconds), 'הצבע הוצג ✓'),
            icon: const Icon(Icons.palette),
            label: const Text('להציג בנורה'),
          ),
          Text('צבע חופשי נוצר מהבהוב מהיר, כמו באתר, ומוצג רק לזמן שנבחר.', style: TextStyle(fontSize: 12, color: RK.muted)),
          if (msg != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(msg!)),
        ]),
      ),
    );
  }
}

/// חיישנים חיים: מרחק, הטיה, צבע וכפתורי מגע.
class M5SensorPanel extends StatefulWidget {
  const M5SensorPanel({super.key});
  @override
  State<M5SensorPanel> createState() => _M5SensorPanelState();
}

class _M5SensorPanelState extends State<M5SensorPanel> {
  Map<String, double?> v = {};
  Timer? _timer;
  bool live = false, reading = false;
  String? err;

  String? _touchInfo;

  Future<void> _probeTouch() async {
    setState(() => reading = true);
    try {
      final (fn, val, all) = await app.m5.probeTouch();
      _touchInfo = fn == 'none'
          ? 'לא נמצאה פונקציית מגע בבקר. הפונקציות שהבקר מכיר: ${all.isEmpty ? '—' : all.replaceAll('|', ', ')}\nשלחו לי את הרשימה ואוסיף.'
          : 'נמצא: sensor.$fn(P${M5Ports.touch}) = $val\nלחצו על החיישן ובדקו שוב — הערך צריך להשתנות.';
    } catch (e) {
      _touchInfo = 'שגיאה: $e';
    }
    if (mounted) setState(() => reading = false);
  }

  Future<void> _read() async {
    if (reading || !mounted) return;
    reading = true;
    try {
      final s = await app.m5.readSensors();
      if (mounted) setState(() {
        v = s;
        err = s.isEmpty ? 'לא התקבלו ערכים' : null;
      });
    } catch (e) {
      if (mounted) setState(() => err = '$e');
    }
    reading = false;
  }

  void _toggle(bool on) {
    setState(() => live = on);
    _timer?.cancel();
    if (on) {
      _read();
      _timer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _read());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _f(String k, {String unit = ''}) {
    if (!v.containsKey(k)) return '—';
    final x = v[k];
    return x == null ? 'לא מחובר' : '${x % 1 == 0 ? x.toInt() : x.toStringAsFixed(1)}$unit';
  }

  String _btn(String k) => !v.containsKey(k) ? '—' : (v[k] == null ? 'לא מחובר' : (v[k]! > 0 ? 'לחוץ ●' : 'לא לחוץ'));

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData i, String name, String val) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: RK.navy2, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Icon(i, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(name, style: TextStyle(color: RK.muted))),
            Text(val, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(child: Text('חיישנים', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
            const Text('קריאה חיה'),
            Switch(value: live, onChanged: _toggle),
          ]),
          const SizedBox(height: 6),
          tile(Icons.straighten, 'מרחק (P${M5Ports.distance})', _f('dist', unit: ' ס״מ')),
          const SizedBox(height: 6),
          tile(Icons.screen_rotation, 'הטיה X (P${M5Ports.tilt})', _f('tilt0')),
          const SizedBox(height: 6),
          tile(Icons.screen_rotation_alt, 'הטיה Y (P${M5Ports.tilt})', _f('tilt1')),
          const SizedBox(height: 6),
          tile(Icons.height, 'הטיה Z (P${M5Ports.tilt})', _f('tilt2')),
          const SizedBox(height: 6),
          tile(Icons.palette, 'חיישן צבע (P${M5Ports.color})', _f('color')),
          const SizedBox(height: 6),
          tile(Icons.touch_app, 'חיישן מגע חיצוני (P${M5Ports.touch})', _btn('touch')),
          const SizedBox(height: 6),
          tile(Icons.smart_button, 'כפתור בבקר — שמאל', _btn('btnL')),
          const SizedBox(height: 6),
          tile(Icons.smart_button, 'כפתור בבקר — ימין', _btn('btnR')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(onPressed: reading ? null : _read, icon: const Icon(Icons.refresh), label: const Text('קריאה עכשיו'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(onPressed: reading ? null : _probeTouch, icon: const Icon(Icons.touch_app), label: const Text('בדיקת מגע'))),
          ]),
          if (_touchInfo != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: SelectableText(_touchInfo!, style: const TextStyle(fontSize: 13)),
            ),
          if (err != null) Text(err!, style: const TextStyle(color: Color(0xFFFF8A95))),
          Text('חיישן שלא מחובר יראה "לא מחובר". יחידות ההטיה וקודי הצבע עדיין לא אומתו על רובוט.', style: TextStyle(fontSize: 12, color: RK.muted)),
        ]),
      ),
    );
  }
}

/// טקסט על מסך הבקר — עברית (אות אחר אות או מילה נעה) ואנגלית.
class M5TextPanel extends StatefulWidget {
  const M5TextPanel({super.key});
  @override
  State<M5TextPanel> createState() => _M5TextPanelState();
}

class _M5TextPanelState extends State<M5TextPanel> {
  final _ctl = TextEditingController(text: 'שלום');
  bool scrolling = false;
  double seconds = 0.4;
  String? msg;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final t = _ctl.text;
    final heb = HebrewDisplay.hasHebrew(t);
    final err = heb ? HebrewDisplay.validate(t) : (t.trim().isEmpty ? 'כתבו טקסט' : null);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('טקסט על מסך הבקר', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          TextField(
            controller: _ctl,
            maxLength: HebrewDisplay.maxChars,
            decoration: const InputDecoration(hintText: 'עברית או English'),
            onChanged: (_) => setState(() {}),
          ),
          if (err != null) Text(err, style: const TextStyle(color: Color(0xFFFF8A95))),
          if (heb && err == null) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(children: [
                for (final f in HebrewDisplay.letters(t))
                  Padding(padding: const EdgeInsets.all(3), child: _Mini(f)),
              ]),
            ),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: false, label: Text('אות אחר אות')), ButtonSegment(value: true, label: Text('מילה נעה'))],
              selected: {scrolling},
              onSelectionChanged: (v) => setState(() {
                scrolling = v.first;
                seconds = scrolling ? 0.1 : 0.4;
              }),
            ),
            Row(children: [
              Text(scrolling ? 'מהירות' : 'זמן לאות'),
              Expanded(child: Slider(min: 0.05, max: 1.5, divisions: 29, value: seconds, label: '${seconds.toStringAsFixed(2)} ש׳', onChanged: (v) => setState(() => seconds = double.parse(v.toStringAsFixed(2))))),
            ]),
          ] else if (!heb)
            Text('אנגלית נכתבת בפקודת המסך של הבקר עצמו.', style: TextStyle(fontSize: 12, color: RK.muted)),
          FilledButton.icon(
            onPressed: busy || err != null
                ? null
                : () async {
                    setState(() {
                      busy = true;
                      msg = null;
                    });
                    try {
                      await app.m5.showText(t, scrolling: scrolling, seconds: seconds);
                      msg = 'מוצג על הבקר ✓';
                    } catch (e) {
                      msg = 'שגיאה: $e';
                    }
                    if (mounted) setState(() => busy = false);
                  },
            icon: const Icon(Icons.text_fields),
            label: const Text('לכתוב על הבקר'),
          ),
          if (msg != null) Text(msg!),
        ]),
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  final List<bool> px;
  const _Mini(this.px);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: const Color(0xFF29194C), borderRadius: BorderRadius.circular(6)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var y = 0; y < 5; y++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var x = 0; x < 7; x++)
                  Container(width: 5, height: 5, margin: const EdgeInsets.all(0.6), color: px[y * 7 + x] ? Colors.white : const Color(0xFF604298)),
              ]),
          ]),
        ),
      );
}
