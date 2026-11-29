import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import '../m5_protocol/m5_frames.dart';
import 'robot_controller.dart';

/// חיבור BLE לבקר M5-RCU: סריקה לפי שירות FFE0, חיבור עם ניסיונות חוזרים,
/// אימות זהות, דופק קבוע וחיבור מחדש.
///
/// פקודות תנועה, אור וצליל: pending hardware verification — לא נשלחים בייטים שלא אומתו.
class M5BleController extends RobotController {
  final _status = StreamController<RobotStatus>.broadcast();
  RobotStatus _last = const RobotStatus(LinkState.disconnected, 'לא מחובר');
  BluetoothDevice? _device;
  BluetoothCharacteristic? _char;
  StreamSubscription<List<int>>? _rx;
  StreamSubscription<BluetoothConnectionState>? _conn;
  Timer? _heartbeat;
  bool _userClosed = false;
  M5Identity? identity;
  int? latencyMs;
  final _waiters = <Completer<M5Identity>>[];
  late final M5FrameParser _parser = M5FrameParser(onFrame: _onFrame);

  /// נקרא כשהחיבור אבד — מנוע המחוות מחובר לכאן כדי לעצור.
  void Function()? onLinkLost;

  @override
  Stream<RobotStatus> get status => _status.stream;
  @override
  RobotStatus get lastStatus => _last;

  void _set(LinkState s, String msg) {
    _last = RobotStatus(s, msg, deviceId: identity?.id);
    if (!_status.isClosed) _status.add(_last);
  }

  /// סורק בקרים. מחזיר רשימה (הראשון = החזק ביותר).
  Future<List<ScanResult>> scan({Duration timeout = const Duration(seconds: 6), bool showAll = false}) async {
    if (await FlutterBluePlus.isSupported == false) {
      throw Exception('המכשיר לא תומך ב-Bluetooth LE');
    }
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      throw Exception('Bluetooth כבוי. הדליקו אותו ונסו שוב.');
    }
    _set(LinkState.connecting, 'מחפשים בקר M5…');
    final found = <String, ScanResult>{};
    final sub = FlutterBluePlus.onScanResults.listen((rs) {
      for (final r in rs) {
        found[r.device.remoteId.str] = r;
      }
    });
    await FlutterBluePlus.startScan(
      withServices: showAll ? [] : [Guid(M5Frames.serviceShort)],
      timeout: timeout,
    );
    await FlutterBluePlus.isScanning.where((s) => s == false).first;
    await sub.cancel();
    final list = found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    if (list.isEmpty) _set(LinkState.disconnected, 'לא נמצא בקר. בדקו שהוא דולק וקרוב.');
    return list;
  }

  Future<void> connectTo(BluetoothDevice d) async {
    _device = d;
    _userClosed = false;
    await _open();
  }

  @override
  Future<void> connect() async {
    final list = await scan();
    if (list.isEmpty) throw Exception('לא נמצא בקר M5');
    await connectTo(list.first.device);
  }

  Future<void> _open() async {
    final d = _device!;
    _set(LinkState.connecting, 'מתחברים אל ${d.platformName.isEmpty ? 'הבקר' : d.platformName}…');
    Object? err;
    for (var i = 0; i < 3; i++) {
      try {
        await d.connect(timeout: const Duration(seconds: 10), autoConnect: false);
        err = null;
        break;
      } catch (e) {
        err = e;
        await Future<void>.delayed(Duration(milliseconds: 300 << i));
      }
    }
    if (err != null) throw Exception('החיבור נכשל: $err');

    await _conn?.cancel();
    _conn = d.connectionState.listen((s) {
      if (s == BluetoothConnectionState.disconnected) _lost();
    });

    final services = await d.discoverServices();
    BluetoothCharacteristic? ch;
    for (final s in services) {
      if (s.uuid.str128.toLowerCase() != M5Frames.service128) continue;
      for (final c in s.characteristics) {
        if (c.uuid.str128.toLowerCase() == M5Frames.characteristic128) ch = c;
      }
    }
    if (ch == null) {
      await d.disconnect();
      throw Exception('ההתקן לא כולל שירות FFE0/FFE1 — כנראה שזה לא בקר M5.');
    }
    if (!ch.properties.notify && !ch.properties.indicate) {
      throw Exception('המאפיין FFE1 לא תומך בהתראות.');
    }
    _char = ch;
    await _rx?.cancel();
    _rx = ch.onValueReceived.listen(_parser.push);
    d.cancelWhenDisconnected(_rx!);
    await ch.setNotifyValue(true);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await identify();
    _startHeartbeat();
    _set(LinkState.connected, 'מחובר ✓ · ${identity!.id}');
  }

  void _onFrame(M5Frame f) {
    final id = identifyFrame(f);
    if (id == null) return;
    for (final w in List.of(_waiters)) {
      if (!w.isCompleted) w.complete(id);
    }
    _waiters.clear();
  }

  Future<void> _write(List<int> bytes) async {
    final c = _char;
    if (c == null) throw Exception('אין חיבור');
    final withoutResponse = !c.properties.write && c.properties.writeWithoutResponse;
    await c.write(bytes, withoutResponse: withoutResponse);
  }

  Future<M5Identity> identify({int tries = 3, Duration timeout = const Duration(milliseconds: 2500)}) async {
    for (var i = 0; i < tries; i++) {
      final w = Completer<M5Identity>();
      _waiters.add(w);
      final sent = DateTime.now();
      try {
        await _write(M5Frames.identifyRequest());
        final id = await w.future.timeout(timeout);
        latencyMs = DateTime.now().difference(sent).inMilliseconds;
        identity = id;
        return id;
      } catch (_) {
        _waiters.remove(w);
      }
    }
    throw Exception('ההתקן התחבר אבל לא אושר כבקר M5. בדקו שאין אפליקציה אחרת מחוברת אליו.');
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 4), (_) async {
      if (_last.link != LinkState.connected && _last.link != LinkState.weak) return;
      try {
        await identify(tries: 1);
        _set(LinkState.connected, 'מחובר ✓ · ${latencyMs}ms');
      } catch (_) {
        _set(LinkState.weak, 'הקשר חלש — התקרבו לבקר');
      }
    });
  }

  Future<void> _lost() async {
    _heartbeat?.cancel();
    _char = null;
    onLinkLost?.call();
    if (_userClosed) return;
    for (var i = 0; i < 3; i++) {
      _set(LinkState.connecting, 'החיבור נותק. מתחברים מחדש (${i + 1}/3)…');
      await Future<void>.delayed(Duration(milliseconds: 800 << i));
      if (_userClosed) return;
      try {
        await _open();
        return;
      } catch (_) {}
    }
    _set(LinkState.disconnected, 'הבקר נותק. לחצו "חיבור" כדי לנסות שוב.');
  }

  @override
  Future<void> disconnect() async {
    _userClosed = true;
    _heartbeat?.cancel();
    await _rx?.cancel();
    await _conn?.cancel();
    try {
      await _device?.disconnect();
    } catch (_) {}
    _char = null;
    _set(LinkState.disconnected, 'Bluetooth נותק');
  }

  // ---- ממתין לאימות חומרה ----
  @override
  Future<void> drive(double speed, {Duration maxDuration = const Duration(milliseconds: 1200)}) =>
      throw PendingHardwareVerification('drive');
  @override
  Future<void> turn(double direction, {Duration maxDuration = const Duration(milliseconds: 1200)}) =>
      throw PendingHardwareVerification('turn');
  @override
  Future<void> stop() => throw PendingHardwareVerification('stop');
  @override
  Future<void> setLight(int r, int g, int b) => throw PendingHardwareVerification('setLight');
  @override
  Future<void> playSound(int tone) => throw PendingHardwareVerification('playSound');

  @override
  void dispose() {
    disconnect();
    _status.close();
  }
}
