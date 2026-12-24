import 'dart:io' show Platform;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../main.dart';
import '../robot_transport/robot_controller.dart';
import 'hand_magic_screen.dart';
import 'm5_panels.dart';
import 'm5_settings.dart';
import '../diagnostics/error_journal.dart';
import 'battery.dart';
import 'errors_screen.dart';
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
  String? _result;

  // ignore: non_constant_identifier_names
  (String, Future<void> Function()) _T(String label, Future<void> Function() f) => (label, f);

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      await f();
      _result ??= 'נשלח ✓';
    } on PendingHardwareVerification catch (e) {
      _result = e.what;
    } catch (e) {
      _result = 'שגיאה: $e';
    }
    if (mounted) setState(() => _busy = false);
  }
  StreamSubscription<RobotStatus>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = app.m5.status.listen((_) {
      if (mounted) setState(() {});
    });
    // נכנסים למסך — מתחברים לבד לבקר האחרון של המכשיר הזה
    if (app.m5.lastDeviceId != null && !app.m5.isConnected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_busy) _reconnect();
      });
    }
  }

  /// אחרי חיבור: חלון הגדרת הרובוט (מידות, כיוונים, מהירות). אפשר לבטל לבקר מסוים.
  Future<void> _afterConnect() async {
    if (!mounted || !app.m5.isConnected) return;
    final id = app.m5.lastDeviceId ?? '';
    final key = 'm5_setup_skip_$id';
    if (app.pins.prefs.getBool(key) ?? false) return;
    var skip = false;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(c).height * 0.85,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
              Text('🤖 הגדרת הרובוט — ${app.m5.lastDeviceName ?? 'M5'}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('בודקים מהירות, כיוונים, קוטר גלגל ומרחק בין הגלגלים — לפיהם מחושבות הפניות במעלות.',
                  style: TextStyle(color: RK.muted, fontSize: 15, height: 1.4)),
              const SizedBox(height: 10),
              M5DriveSettings(onChanged: () => set(() {})),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: skip,
                onChanged: (v) => set(() => skip = v ?? false),
                title: const Text('לא להציג שוב בבקר הזה'),
              ),
              FilledButton(onPressed: () => Navigator.pop(c), child: const Text('סיום')),
            ]),
          ),
        ),
      ),
    );
    if (skip) await app.pins.prefs.setBool(key, true);
    if (mounted) setState(() {});
  }

  Future<void> _connectId(String id) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _permissions()) throw Exception('צריך אישור Bluetooth כדי להתחבר לרובוט');
      await app.m5.connectTo(BluetoothDevice.fromId(id));
    } catch (e) {
      _error = '${e.toString().replaceFirst('Exception: ', '')}\nאפשר גם "חיפוש בקר".';
    }
    if (mounted) setState(() => _busy = false);
    await _afterConnect();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<bool> _permissions() async {
    // אייפון: אין הרשאות סריקה/מיקום — המערכת שואלת על Bluetooth בעצמה בחיבור הראשון
    if (Platform.isIOS) return true;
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

  Future<void> _reconnect() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (!await _permissions()) throw Exception('צריך אישור Bluetooth כדי להתחבר לרובוט');
      await app.m5.reconnectLast();
    } catch (e) {
      _error = '${e.toString().replaceFirst('Exception: ', '')}\nאפשר גם "חיפוש בקר".';
    }
    if (mounted) setState(() => _busy = false);
    await _afterConnect();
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
    await _afterConnect();
  }

  @override
  Widget build(BuildContext context) {
    final st = app.m5.lastStatus;
    final connected = st.link == LinkState.connected || st.link == LinkState.weak;
    final dotColor = switch (st.link) {
      LinkState.connected => RK.green,
      LinkState.weak => RK.orange,
      LinkState.connecting => RK.sky,
      LinkState.disconnected => RK.textA(0.38),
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
                  style: TextStyle(color: RK.muted)),
            ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: const TextStyle(color: Color(0xFFFF8A95), fontSize: 16)),
            ),
          const SizedBox(height: 16),
          if (!connected) ...[
            if (app.m5.lastDeviceId != null) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1F8A5B)),
                onPressed: _busy ? null : _reconnect,
                icon: const Icon(Icons.bluetooth_connected),
                label: Text('התחברות מחדש ל-${app.m5.lastDeviceName ?? 'M5'}'),
              ),
              const SizedBox(height: 8),
            ],
            for (final r in app.recentM5.skip(1))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : () => _connectId(r.$1),
                  icon: const Icon(Icons.history),
                  label: Text('בקר קודם: ${r.$2}'),
                ),
              ),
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
            const SizedBox(height: 20),
            Row(children: [
              const Expanded(child: Text('הגדרות נסיעה', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              TextButton.icon(
                onPressed: () async {
                  await app.pins.prefs.remove('m5_setup_skip_${app.m5.lastDeviceId}');
                  await _afterConnect();
                },
                icon: const Icon(Icons.tune),
                label: const Text('חלון הגדרה'),
              ),
            ]),
            const SizedBox(height: 6),
            M5DriveSettings(onChanged: () => setState(() {})),
            const SizedBox(height: 12),
            const M5LedPanel(),
            const SizedBox(height: 12),
            const M5SensorPanel(),
            const SizedBox(height: 12),
            const M5TextPanel(),
            const SizedBox(height: 16),
            const Text('בדיקות — בפעם הראשונה הרימו את הרובוט, גלגלים באוויר', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            if (!app.m5.motionEnabled)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('כדי שהמנועים יזוזו — הפעילו למעלה "הרובוט האמיתי זז".', style: TextStyle(color: RK.accentText)),
              ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _T('M1 קדימה 1ש', () => app.m5.testMotor(1, app.m5.config.speed)),
              _T('M1 אחורה 1ש', () => app.m5.testMotor(1, -app.m5.config.speed)),
              _T('M2 קדימה 1ש', () => app.m5.testMotor(2, app.m5.config.speed)),
              _T('M2 אחורה 1ש', () => app.m5.testMotor(2, -app.m5.config.speed)),
              _T('נסיעה קדימה', () => app.m5.drive(1)),
              _T('נסיעה אחורה', () => app.m5.drive(-1)),
              _T('פנייה ימינה 90°', () => app.m5.turnDegrees(90)),
              _T('פנייה שמאלה 90°', () => app.m5.turnDegrees(-90)),
              _T('LED ירוק', () => app.m5.setLight(0, 255, 0)),
              _T('LED כבוי', () => app.m5.setLight(0, 0, 0)),
              _T('צפצוף', () => app.m5.playSound(1047)),
              _T('שלום על המסך', () => app.m5.showText('שלום')),
              _T('מרחק', () async {
                final v = await app.m5.readDistance();
                _result = 'מרחק: ${v ?? 'לא התקבל'}';
              }),
              _T('הטיה X', () async {
                final v = await app.m5.readTilt(0);
                _result = 'הטיה X: ${v ?? 'לא התקבל'}';
              }),
            ].map((t) => OutlinedButton(onPressed: _busy ? null : () => _run(t.$2), child: Text(t.$1))).toList()),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: RK.red, minimumSize: const Size.fromHeight(64)),
              onPressed: () => _run(() => app.m5.stop()),
              child: const Text('עצירה!', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            ),
            if (_result != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_result!, style: const TextStyle(fontSize: 16))),
            if (app.m5.lastError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('שגיאה אחרונה מהבקר: ${app.m5.lastError}', style: const TextStyle(fontSize: 14, color: Color(0xFFFF8A95))),
              ),
            const BatteryTile(),
            FilledButton.tonalIcon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ErrorsScreen())).then((_) => setState(() {})),
              icon: const Icon(Icons.bug_report),
              label: Text('יומן תקלות (${ErrorJournal.entries.length})${ErrorJournal.entries.any((e) => e.recurring) ? ' · יש חוזרות' : ''}'),
            ),
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: app.m5.log.join('\n')));
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('היומן הועתק — אפשר להדביק בוואטסאפ')));
              },
              icon: const Icon(Icons.copy),
              label: const Text('העתקת יומן הבקר'),
            ),
            const SizedBox(height: 10),
            ExpansionTile(
              title: const Text('יומן בקר'),
              children: [for (final l in app.m5.log.reversed.take(40)) Align(alignment: AlignmentDirectional.centerStart, child: Text(l, style: const TextStyle(fontSize: 12)))],
            ),
          ],
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: RK.warnBg, borderRadius: BorderRadius.circular(14)),
            child: const Text(
              'הרובוט האמיתי זז רק אחרי שמפעילים את "הרובוט האמיתי זז" בהגדרות הנסיעה. '
              'כל פקודת תנועה נעצרת לבד בבקר אחרי עד 2 שניות, והכפתור האדום עוצר מיד.',
              style: TextStyle(fontSize: 14),
            ),
          ),
        ]),
      ),
    );
  }
}
