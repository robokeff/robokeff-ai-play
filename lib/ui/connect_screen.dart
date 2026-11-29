import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../main.dart';
import '../robot_transport/robot_controller.dart';
import 'hand_magic_screen.dart';
import 'theme.dart';

/// חיבור לבקר M5: סריקה, בחירה, אימות זהות.
class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});
  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  List<ScanResult> _found = [];
  bool _busy = false;
  String? _error;
  StreamSubscription<RobotStatus>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = app.m5.status.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<bool> _permissions() async {
    final r = await [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.locationWhenInUse].request();
    final ok = (r[Permission.bluetoothScan]?.isGranted ?? false) && (r[Permission.bluetoothConnect]?.isGranted ?? false);
    // באנדרואיד ישן (11 ומטה) מספיקה הרשאת מיקום
    return ok || (r[Permission.locationWhenInUse]?.isGranted ?? false);
  }

  Future<void> _scan({bool all = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _permissions()) throw Exception('צריך אישור Bluetooth כדי למצוא את הרובוט');
      _found = await app.m5.scan(showAll: all);
      if (_found.isEmpty) _error = all ? 'לא נמצאו התקנים.' : 'לא נמצא בקר M5. נסו "הצג את כל ההתקנים".';
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _connect(ScanResult r) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await app.m5.connectTo(r.device);
    } catch (e) {
      _error = e.toString().replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final st = app.m5.lastStatus;
    final connected = st.link == LinkState.connected || st.link == LinkState.weak;
    final dotColor = switch (st.link) {
      LinkState.connected => RK.green,
      LinkState.weak => RK.orange,
      LinkState.connecting => RK.sky,
      LinkState.disconnected => Colors.white38,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('חיבור לרובוט M5')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(22)),
            child: Row(children: [
              Container(width: 16, height: 16, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
              const SizedBox(width: 12),
              Expanded(child: Text(st.message, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
            ]),
          ),
          if (app.m5.identity != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('מזהה: ${app.m5.identity} · גרסה ${app.m5.identity!.version} · ${app.m5.latencyMs ?? '-'}ms',
                  style: const TextStyle(color: RK.muted)),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFFF8A95), fontSize: 16)),
            ),
          const SizedBox(height: 16),
          if (!connected) ...[
            FilledButton.icon(
              onPressed: _busy ? null : () => _scan(),
              icon: const Icon(Icons.bluetooth_searching),
              label: Text(_busy ? 'מחפשים…' : 'חיפוש בקר'),
            ),
            TextButton(onPressed: _busy ? null : () => _scan(all: true), child: const Text('לא מופיע? הצג את כל ההתקנים')),
            for (final r in _found)
              Card(
                color: RK.navy2,
                child: ListTile(
                  title: Text(r.device.platformName.isEmpty ? 'התקן ללא שם' : r.device.platformName),
                  subtitle: Text('${r.device.remoteId.str} · אות ${r.rssi}'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: _busy ? null : () => _connect(r),
                ),
              ),
          ] else ...[
            FilledButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HandMagicScreen(useM5: true))),
              child: const Text('לשחק עם הרובוט'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: () => app.m5.disconnect(), child: const Text('ניתוק')),
          ],
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFF5C2A00), borderRadius: BorderRadius.circular(14)),
            child: const Text(
              'החיבור והזיהוי פועלים. פקודות התנועה, האור והצליל ממתינות לאימות מול בקר אמיתי, ולכן הרובוט עוד לא יזוז. '
              'בזמן בדיקות — הרימו את הרובוט כך שהגלגלים באוויר.',
              style: TextStyle(fontSize: 14),
            ),
          ),
        ]),
      ),
    );
  }
}
