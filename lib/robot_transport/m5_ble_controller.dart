import 'dart:io' show Platform;
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../m5_protocol/m5_frames.dart';
import '../m5_protocol/m5_repl.dart';
import '../media/hebrew_display.dart';
import 'robot_controller.dart';
import '../diagnostics/error_journal.dart';

/// חיבור BLE לבקר M5-RCU לפי קוד האתר "מתכנתים בכיף" (גרסה 410):
/// זיהוי במסגרות 86 AB … CF, ואז MicroPython raw REPL לפקודות.
///
/// בטיחות:
/// - תנועה פיזית כבויה כברירת מחדל ([motionEnabled]). מדליקים רק מלוח הניהול, אחרי בדיקה עם גלגלים באוויר.
/// - כל פקודת תנועה היא תוכנית מוגבלת בזמן עם try/finally על הבקר — היא עוצרת לבד גם אם החיבור נקטע.
/// - עצירה תמיד מותרת ותמיד קודמת לכל פקודה אחרת.
class M5BleController extends RobotController {
  final _status = StreamController<RobotStatus>.broadcast();
  RobotStatus _last = const RobotStatus(LinkState.disconnected, 'לא מחובר');
  BluetoothDevice? _device;
  BluetoothCharacteristic? _char;
  StreamSubscription<List<int>>? _rx;
  StreamSubscription<BluetoothConnectionState>? _conn;
  bool _userClosed = false;
  int _linkGen = 0; // חיבור חדש מבטל ניסיונות חיבור-מחדש ישנים
  Future<void>? _opening; // לא פותחים שני חיבורים במקביל
  /// הבקר האחרון שהתחברנו אליו — להתחברות מחדש מהירה בלי סריקה.
  String? lastDeviceId, lastDeviceName;
  void Function(String id, String name)? onRemember;
  M5Identity? identity;
  int? latencyMs;
  final List<int> _raw = [];
  final _rawWaiters = <(bool Function(List<int>), Completer<void>)>[];
  final _idWaiters = <Completer<M5Identity>>[];
  late final M5FrameParser _parser = M5FrameParser(onFrame: _onFrame);

  bool _replReady = false; // נמצאים ב-raw REPL וממתינים לתוכנית
  bool _programRunning = false;
  Future<void> _lock = Future.value();
  int _stopGeneration = 0;

  /// מודלק רק מלוח הניהול.
  bool motionEnabled = false;
  M5MotorConfig config = M5MotorConfig();
  final log = <String>[];

  /// השגיאה האחרונה שהבקר החזיר (למשל מודול חסר בקושחה).
  String? lastError;

  /// נקרא כשהחיבור אבד — מנוע המחוות מחובר לכאן כדי לעצור.
  void Function()? onLinkLost;

  @override
  Stream<RobotStatus> get status => _status.stream;
  @override
  RobotStatus get lastStatus => _last;

  /// לבדיקות אוטומטיות: "חוט" מדומה במקום Bluetooth. מקבל את הבייטים שנשלחים לבקר, ו-[testReceive] מחזיר תשובות.
  void Function(List<int>)? _testWire;
  @visibleForTesting
  void attachTestWire(void Function(List<int>) wire) {
    _testWire = wire;
    motionEnabled = true;
    _set(LinkState.connected, 'בדיקה');
  }

  @visibleForTesting
  void testReceive(List<int> bytes) => _onBytes(bytes);

  bool get _linked => _char != null || _testWire != null;
  bool get isConnected => _linked && (_last.link == LinkState.connected || _last.link == LinkState.weak);

  void _set(LinkState s, String msg) {
    _last = RobotStatus(s, msg, deviceId: identity?.id);
    if (!_status.isClosed) _status.add(_last);
  }

  static final _errorish = RegExp(r'failed|error|exception|timed out|busy|canceled|לא ענה|שגיאה|לא התקבל|נותק', caseSensitive: false);

  void _log(String s) {
    if (_errorish.hasMatch(s)) ErrorJournal.record(s);
    log.add('${DateTime.now().toIso8601String().substring(11, 19)} $s');
    if (log.length > 200) log.removeAt(0);
  }

  // ================= סריקה וחיבור =================

  /// סורק בקרים. ברירת מחדל: שמות שמתחילים ב-M5 (כמו באתר). showAll: כל ההתקנים.
  Future<List<ScanResult>> scan({Duration timeout = const Duration(seconds: 6), bool showAll = false}) async {
    if (await FlutterBluePlus.isSupported == false) throw Exception('המכשיר לא תומך ב-Bluetooth LE');
    await ensureBluetoothOn();
    final wasConnected = isConnected; // בקר מחובר לא משדר — אסור לסמן אותו "לא נמצא"
    if (FlutterBluePlus.isScanningNow) {
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }
    if (!wasConnected) _set(LinkState.connecting, 'מחפשים בקר M5…');
    final found = <String, ScanResult>{};
    final sub = FlutterBluePlus.onScanResults.listen((rs) {
      for (final r in rs) {
        final name = r.device.platformName.isNotEmpty ? r.device.platformName : r.advertisementData.advName;
        final isM5 = name.toUpperCase().startsWith('M5') ||
            r.advertisementData.serviceUuids.any((u) => u.str128.toLowerCase() == M5Frames.service128);
        if (showAll || isM5) found[r.device.remoteId.str] = r;
      }
    });
    try {
      await FlutterBluePlus.startScan(timeout: timeout);
      await FlutterBluePlus.isScanning.where((s) => s == false).first.timeout(timeout + const Duration(seconds: 4));
    } on TimeoutException {
      _log('scan stuck → stop');
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    } finally {
      await sub.cancel();
    }
    final list = found.values.toList()..sort((a, b) => b.rssi.compareTo(a.rssi));
    if (list.isEmpty && !wasConnected && !isConnected) _set(LinkState.disconnected, 'לא נמצא בקר. בדקו שהוא דולק וקרוב, או לחצו "התחברות מחדש".');
    return list;
  }

  /// מחכה למצב האמיתי של ה-Bluetooth. מיד כשהאפליקציה עולה המצב "לא ידוע" —
  /// אסור לפרש את זה ככבוי. אם הוא באמת כבוי, מבקשים מאנדרואיד להדליק.
  Future<void> ensureBluetoothOn() async {
    // כבר דלוק — ממשיכים מיד (בלי הרשאות שוב ובלי לבקש להדליק)
    if (FlutterBluePlus.adapterStateNow == BluetoothAdapterState.on) return;
    if (!Platform.isIOS) {
      final need = [Permission.bluetoothScan, Permission.bluetoothConnect, Permission.locationWhenInUse];
      final granted = await Future.wait(need.map((p) => p.isGranted));
      if (granted.contains(false)) await need.request();
    }
    Future<BluetoothAdapterState> settled(Duration t) => FlutterBluePlus.adapterState
        .where((s) => s != BluetoothAdapterState.unknown && s != BluetoothAdapterState.turningOn)
        .first
        .timeout(t, onTimeout: () => FlutterBluePlus.adapterStateNow);
    var st = await settled(const Duration(seconds: 4));
    _log('adapter: $st');
    if (st == BluetoothAdapterState.on) return;
    if (st == BluetoothAdapterState.unauthorized) {
      throw Exception('אין הרשאת Bluetooth. אשרו "מכשירים בקרבת מקום" בהגדרות האפליקציה.');
    }
    // רק אם הוא באמת כבוי — מבקשים מהמערכת להדליק (ולא נתקעים: מוגבל בזמן)
    if (st == BluetoothAdapterState.off && Platform.isIOS) {
      throw Exception('ה-Bluetooth כבוי. מדליקים אותו במרכז הבקרה ומנסים שוב.');
    }
    if (st == BluetoothAdapterState.off) {
      try {
        await FlutterBluePlus.turnOn(timeout: 8).timeout(const Duration(seconds: 9));
      } catch (_) {}
      st = await FlutterBluePlus.adapterState
          .where((s) => s == BluetoothAdapterState.on)
          .first
          .timeout(const Duration(seconds: 6), onTimeout: () => FlutterBluePlus.adapterStateNow);
    }
    if (st != BluetoothAdapterState.on) throw Exception('Bluetooth כבוי. הדליקו אותו ונסו שוב.');
  }

  Future<void> connectTo(BluetoothDevice d) async {
    if (isConnected && _device?.remoteId == d.remoteId) return; // כבר מחובר לבקר הזה
    if (_device != null && _device!.remoteId != d.remoteId) {
      try {
        await _device!.disconnect();
      } catch (_) {}
    }
    _device = d;
    _userClosed = false;
    _linkGen++;
    await _openOnce();
  }

  /// התחברות מחדש לבקר האחרון — בלי סריקה (בקר שכבר מחובר לטלפון לא מופיע בסריקה).
  Future<void> reconnectLast() async {
    await ensureBluetoothOn();
    // אם הטלפון עדיין מחובר לבקר ברמת המערכת — משתמשים בחיבור הזה
    for (final d in FlutterBluePlus.connectedDevices) {
      final n = d.platformName.toUpperCase();
      if (d.remoteId.str == lastDeviceId || n.startsWith('M5')) return connectTo(d);
    }
    final id = lastDeviceId;
    if (id == null) throw Exception('עוד לא התחברנו לבקר. לחצו "חיפוש בקר".');
    await connectTo(BluetoothDevice.fromId(id));
  }

  Future<void> _openOnce() {
    final o = _opening;
    if (o != null) return o;
    final f = _open().whenComplete(() => _opening = null);
    _opening = f;
    return f;
  }

  @override
  Future<void> connect() async {
    if (isConnected) return;
    if (lastDeviceId != null) {
      try {
        await reconnectLast();
        return;
      } catch (_) {}
    }
    final list = await scan();
    if (list.isEmpty) throw Exception('לא נמצא בקר M5');
    await connectTo(list.first.device);
  }

  Future<void> _open() async {
    final d = _device!;
    _turnLoaded = false;
    _replReady = false;
    _programRunning = false;
    _set(LinkState.connecting, 'מתחברים אל ${d.platformName.isEmpty ? 'הבקר' : d.platformName}…');
    Object? err;
    for (var i = 0; i < 3; i++) {
      try {
        // mtu: null — בלי לבקש חבילות גדולות; בקרים כמו M5 נתקעים על זה (timeout / 133)
        if (!d.isConnected) await d.connect(timeout: const Duration(seconds: 12), autoConnect: false, mtu: null);
        err = null;
        break;
      } catch (e) {
        err = e;
        _log('connect ${i + 1} failed: $e');
        try {
          await d.disconnect(); // משחרר חיבור תקוע לפני ניסיון נוסף
        } catch (_) {}
        // שגיאת 133/147 באנדרואיד: מנקים את זיכרון החיבור של הטלפון לבקר
        if (!Platform.isIOS && ('$e'.contains('133') || '$e'.contains('147'))) {
          try {
            await d.clearGattCache();
          } catch (_) {}
        }
        await Future<void>.delayed(Duration(milliseconds: 300 << i));
      }
    }
    if (err != null) throw Exception('החיבור נכשל: $err');

    await _conn?.cancel();
    _conn = d.connectionState.listen((s) {
      if (s == BluetoothConnectionState.disconnected) _lost();
    });

    final services = await d.discoverServices().timeout(const Duration(seconds: 12));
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
    _char = ch;
    await _rx?.cancel();
    _rx = ch.onValueReceived.listen(_onBytes);
    d.cancelWhenDisconnected(_rx!);
    await ch.setNotifyValue(true); // האתר מדליק התראות לפני הזיהוי
    await Future<void>.delayed(const Duration(milliseconds: 150));
    // קישור מהיר ויציב יותר (אנדרואיד): עדיפות גבוהה = פחות השהיה בשלט ובקול
    try {
      await d.requestConnectionPriority(connectionPriorityRequest: ConnectionPriority.high);
    } catch (_) {}
    await _setup();
    lastDeviceId = d.remoteId.str;
    lastDeviceName = d.platformName.isEmpty ? 'M5' : d.platformName;
    onRemember?.call(lastDeviceId!, lastDeviceName!);
    motionEnabled = true; // מתחברים = הרובוט האמיתי זז (אפשר לכבות במסך החיבור)
    _set(LinkState.connected, 'מחובר ✓ · ${identity!.id}');
  }

  /// כמו באתר: שאילתת גרסה (81), חזרה לפייתון (87), ואם המצב לא DEBUG — מסך דיבאג (90).
  Future<void> _setup() async {
    _set(LinkState.connecting, 'מאמתים שזה בקר M5…');
    M5Identity? id;
    for (final req in [M5Frames.build(0x81), M5Frames.identifyRequest(), M5Frames.build(0x81)]) {
      final w = Completer<M5Identity>();
      _idWaiters.add(w);
      final sent = DateTime.now();
      try {
        await _send(req);
        id = await w.future.timeout(const Duration(milliseconds: 2500));
        latencyMs = DateTime.now().difference(sent).inMilliseconds;
        break;
      } catch (_) {
        _idWaiters.remove(w);
      }
    }
    if (id == null) throw Exception('ההתקן התחבר אבל לא אושר כבקר M5. בדקו שאין אפליקציה אחרת מחוברת אליו.');
    if (identity?.id != id.id) _log('זוהה $id');
    identity = id;
    await _send(M5Frames.build(0x87));
    await Future<void>.delayed(const Duration(milliseconds: 150));
    if (id.variant != 'DEBUG') {
      _raw.clear();
      await _send(M5Frames.build(0x90));
      try {
        await _waitRaw((b) => _contains(b, '>>> '), const Duration(seconds: 5));
      } catch (_) {
        _log('לא התקבל >>> אחרי 90 — ממשיכים');
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
      await _send(M5Frames.build(0x87));
    }
  }

  void _onBytes(List<int> bytes) {
    if (_driverActive) {
      final s = String.fromCharCodes(bytes);
      _driverAcks += 'K\n'.allMatches(s).length + 'K\r'.allMatches(s).length;
      if (s.contains('RKDRV_READY')) _driverReady = true;
    }
    _raw.addAll(bytes);
    if (_raw.length > 8192) _raw.removeRange(0, _raw.length - 8192);
    _parser.push(bytes);
    for (final w in List.of(_rawWaiters)) {
      if (!w.$2.isCompleted && w.$1(_raw)) {
        w.$2.complete();
        _rawWaiters.remove(w);
      }
    }
    // תוכנית הסתיימה: … 04 04 >
    if (_programRunning && M5Repl.result(_raw) != null) {
      final r = M5Repl.result(_raw)!;
      _programRunning = false;
      _replReady = true;
      if (!r.ok) {
        lastError = r.stderr.trim().split('\n').last;
        _log('שגיאה בבקר: ${r.stderr.trim()}');
      }
    }
  }

  void _onFrame(M5Frame f) {
    final id = identifyFrame(f);
    if (id == null) return;
    for (final w in List.of(_idWaiters)) {
      if (!w.isCompleted) w.complete(id);
    }
    _idWaiters.clear();
  }

  static bool _contains(List<int> b, String s) => String.fromCharCodes(b).contains(s);

  Future<void> _waitRaw(bool Function(List<int>) test, Duration timeout) {
    if (test(_raw)) return Future.value();
    final c = Completer<void>();
    _rawWaiters.add((test, c));
    return c.future.timeout(timeout, onTimeout: () {
      _rawWaiters.removeWhere((w) => w.$2 == c);
      throw TimeoutException('הבקר לא ענה');
    });
  }

  /// כתיבה אחת (עד 20 בייטים).
  /// כל הכתיבות לבקר עוברות בתור אחד — שתי כתיבות במקביל באנדרואיד גורמות ל-GATT error ולניתוק.
  Future<void> _wq = Future.value();
  Future<void> _send(List<int> bytes) => _queued(() => _sendNow(bytes));
  Future<void> _queued(Future<void> Function() job) {
    final f = _wq.then((_) => job());
    _wq = f.catchError((_) {});
    return f;
  }

  Future<void> _sendNow(List<int> bytes) async {
    final wire = _testWire;
    if (wire != null) return wire(bytes);
    final c = _char;
    if (c == null) throw Exception('אין חיבור');
    // בלי לחכות לאישור על כל חבילה (כשהבקר תומך) — העלאה מהירה פי כמה. BUSY → ניסיון חוזר למטה.
    final withoutResponse = c.properties.writeWithoutResponse;
    // אנדרואיד: "WRITE_REQUEST_BUSY" = הכתיבה הקודמת עוד לא הסתיימה. מחכים קצת ומנסים שוב — לא מנתקים.
    for (var i = 0;; i++) {
      try {
        await c.write(bytes, withoutResponse: withoutResponse, timeout: 5);
        return;
      } catch (e) {
        final busy = '$e'.contains('BUSY') || '$e'.contains('busy') || '$e'.contains('201');
        if (!busy || i >= 5 || _char == null) rethrow;
        await Future<void>.delayed(Duration(milliseconds: 20 << i));
      }
    }
  }

  /// כתיבה ארוכה: חבילות של 20 בייטים עם 8ms ביניהן, כמו באתר.
  Future<void> _sendChunks(List<int> data) async {
    for (final chunk in M5Repl.split(data, 20)) {
      await _send(chunk);
      await Future<void>.delayed(const Duration(milliseconds: M5Repl.packetDelayMs));
    }
  }

  // ================= raw REPL =================

  Future<void> _runSteps(List<(List<int>, int)> steps) async {
    _raw.clear();
    for (final (bytes, wait) in steps) {
      await _send(bytes);
      if (wait > 0) await Future<void>.delayed(Duration(milliseconds: wait));
    }
    await _waitRaw(M5Repl.hasRawPrompt, const Duration(seconds: 4));
    _replReady = true;
    _programRunning = false;
  }

  /// מריץ תוכנית. אם משהו רץ — קוטעים אותו קודם (Ctrl-C), ה-finally בבקר עוצר את המנועים.
  /// [waitForResult]: לחכות לסיום (לחיישנים); אחרת מספיק "OK".
  /// [cancel]: תוכנית תנועה שאפשר לקטוע באמצע (עצירה או פקודה חדשה) — אחרת "עצור" היה מחכה לסוף הפנייה.
  Future<ReplResult?> _exec(String code, {bool waitForResult = false, Duration timeout = const Duration(seconds: 6), int? gen, Completer<void>? cancel}) {
    if (!identical(code, _driverCode)) _driverActive = false; // תוכנית אחרת מחליפה את השלט המהיר
    bool cancelled() => (cancel?.isCompleted ?? false) || (gen != null && gen != _stopGeneration);
    final job = _lock.then((_) async {
      if (!_linked) throw Exception('אין חיבור');
      // פקודת תנועה שחיכתה בתור ובינתיים נשלחה עצירה — לא שולחים אותה (הרובוט לא יזוז לבד)
      if (cancelled()) return null;
      if (_programRunning || !_replReady) {
        await _runSteps(_replReady || _programRunning ? M5Repl.interruptSteps : M5Repl.enterSteps);
      }
      _raw.clear();
      for (final slice in M5Repl.encode(code)) {
        await _sendChunks(slice.expand((c) => c).toList());
        await Future<void>.delayed(const Duration(milliseconds: M5Repl.sliceDelayMs));
        if (cancelled()) {
          _programRunning = true; // קוד חלקי בבקר — הפקודה הבאה מנקה אותו עם Ctrl-C
          return null;
        }
      }
      await _send(const [M5Repl.ctrlD]);
      _replReady = false;
      _programRunning = true;
      await _waitRaw(M5Repl.accepted, timeout);
      if (!waitForResult) return null;
      final done = _waitRaw((b) => M5Repl.result(b) != null, timeout);
      if (cancel == null) {
        await done;
      } else {
        await Future.any([done, cancel.future]);
        if (cancel.isCompleted && M5Repl.result(_raw) == null) {
          done.ignore();
          return null; // נקטעה — הפקודה הבאה בתור שולחת Ctrl-C, וה-finally בבקר עוצר את המנועים
        }
      }
      return M5Repl.result(_raw);
    });
    _lock = job.then((_) {
      _timeouts = 0;
    }, onError: (Object e) {
      if (e is TimeoutException) _onTimeout();
    });
    return job;
  }

  // ---- "הבקר לא ענה": מאתחלים, ואם חוזר — מתחברים מחדש ----
  int _timeouts = 0;

  void _onTimeout() {
    _timeouts++;
    _replReady = false;
    _programRunning = true; // בפקודה הבאה: Ctrl-C וכניסה מחדש למצב הקוד
    _driverActive = false;
    if (_timeouts >= 2 && !_userClosed && _device != null) {
      _timeouts = 0;
      _log('הבקר לא עונה פעמיים ברצף — מתחברים מחדש');
      _device!.disconnect().catchError((_) {}); // מפעיל את לולאת החיבור-מחדש
    }
  }

  /// קורא ערך חיישן שמודפס כ-ROBOKEFF_VALUE:<ערך>.
  Future<String?> readValue(String expr) async {
    final r = await _exec('import rcu\nimport sensor\nimport motor\nprint("ROBOKEFF_VALUE:" + str($expr))\n', waitForResult: true);
    final m = RegExp(r'ROBOKEFF_VALUE:(\S+)').firstMatch(r?.stdout ?? '');
    return m?.group(1);
  }

  /// כל החיישנים בבת אחת (מרחק, הטיה, צבע, כפתורי מגע).
  Future<Map<String, double?>> readSensors() async {
    final r = await _exec(M5Repl.sensorSnapshot, waitForResult: true);
    return M5Repl.parseSensors(r?.stdout ?? '');
  }

  /// מריץ תוכנית שלמה (מבלוקים) על הבקר. העצירה — stop() הרגיל (Ctrl-C + עצירת מנועים).
  Future<void> runProgram(String code) => _exec(code, timeout: const Duration(seconds: 10));

  Future<void> setLedCode(int code) => _exec(M5Repl.led(code));
  Future<void> setLedMix(int r, int g, int b, {double seconds = 3}) =>
      _exec(M5Repl.rgbMix(r, g, b, seconds: seconds), timeout: Duration(milliseconds: (seconds * 1000).round() + 6000));

  /// מתח הסוללה (וולט) — rcu.GetInVotage כמו באתר. null = לא נתמך.
  double? batteryVolts;
  DateTime? batteryAt;

  Future<double?> readBattery() async {
    final r = await _exec(
        'import rcu\n'
        'f = getattr(rcu, "GetInVotage", None) or getattr(rcu, "GetInVoltage", None)\n'
        'print("ROBOKEFF_BAT:" + (str(f()) if f else "none"))\n',
        waitForResult: true);
    final m = RegExp(r'ROBOKEFF_BAT:(\S+)').firstMatch(r?.stdout ?? '');
    var v = double.tryParse(m?.group(1) ?? '');
    if (v != null && v > 100) v = v / 1000; // מיליוולט → וולט
    batteryVolts = v;
    batteryAt = DateTime.now();
    return v;
  }

  /// בדיקת חיישן מגע חיצוני: (שם הפונקציה שנמצאה, ערך, כל פונקציות Get בבקר).
  Future<(String, String, String)> probeTouch() async {
    final r = await _exec(M5Repl.touchProbe, waitForResult: true);
    final out = r?.stdout ?? '';
    final t = RegExp(r'ROBOKEFF_TOUCH:(\S+?)=(.*)').firstMatch(out);
    final f = RegExp(r'ROBOKEFF_FNS:(.*)').firstMatch(out);
    return (t?.group(1) ?? 'none', (t?.group(2) ?? '').trim(), (f?.group(1) ?? '').trim());
  }

  Future<String?> readDistance() => readValue('sensor.GetHCSR04Data(${M5Ports.distance})');
  Future<String?> readTilt(int axis) => readValue('sensor.GetTiltAxis(${M5Ports.tilt}, $axis)');

  // ================= פקודות =================

  void _requireMotion() {
    if (!motionEnabled) throw PendingHardwareVerification('"הרובוט האמיתי זז" כבוי — מפעילים אותו במסך החיבור');
  }

  // ---- ערוץ תנועה: תמיד רק הפקודה האחרונה (ג'ויסטיק/קול שולחים הרבה) ----
  (int, int, double, int)? _pendingMotion;
  bool _motionLoop = false;

  DateTime lastMotion = DateTime.fromMillisecondsSinceEpoch(0);

  /// תוכנית תנועה שמחכים לסיום שלה (פנייה במעלות / רצף). פקודה חדשה או עצירה קוטעות אותה מיד.
  Completer<void>? _program;
  void _cancelProgram() {
    final c = _program;
    _program = null;
    if (c != null && !c.isCompleted) c.complete();
  }

  /// עד מתי נסיעה מוגבלת בזמן עוד יכולה לרוץ בבקר.
  DateTime _timedUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// מריץ תוכנית תנועה ומחכה לסיום. אם הרובוט עוד נוסע — קודם עוצרים אותו: העלאת תוכנית ארוכה לוקחת
  /// כשנייה, ובזמן הזה הוא היה ממשיך לנסוע ישר. מחזיר null אם נקטעה.
  Future<ReplResult?> _runMotionProgram(String code, Duration timeout) async {
    final gen = _stopGeneration;
    lastMotion = DateTime.now();
    _pendingMotion = null;
    _cancelProgram();
    final me = _program = Completer<void>();
    final moving = DateTime.now().isBefore(_timedUntil);
    _timedUntil = DateTime.fromMillisecondsSinceEpoch(0);
    try {
      if (moving) await _exec(M5Repl.stopAll, waitForResult: true, timeout: const Duration(seconds: 4), gen: gen, cancel: me);
      final r = await _exec(code, waitForResult: true, timeout: timeout, gen: gen, cancel: me);
      if (r == null && !_linked) throw Exception('החיבור לרובוט נותק');
      _learnTurns(r?.stdout ?? '');
      return r;
    } finally {
      if (identical(_program, me)) _program = null;
    }
  }

  Future<void> _motion(int m1, int m2, double secs) async {
    lastMotion = DateTime.now();
    _cancelProgram();
    _timedUntil = lastMotion.add(Duration(milliseconds: (secs * 1000).round() + 1000));
    _pendingMotion = (m1, m2, secs, _stopGeneration);
    if (_motionLoop) return; // הלולאה שרצה תשלח את הפקודה העדכנית
    _motionLoop = true;
    try {
      while (_pendingMotion != null) {
        final p = _pendingMotion!;
        _pendingMotion = null;
        if (p.$4 != _stopGeneration) continue;
        try {
          await _exec(M5Repl.timedMotors(p.$1, p.$2, p.$3), gen: p.$4);
        } catch (e) {
          lastError = '$e';
          _log('motion error: $e');
          if (_pendingMotion == null) {
            // הפקודה הקודמת נקטעה והחדשה נכשלה — לא משאירים מנועים דולקים
            try {
              await _exec(M5Repl.stopAll, timeout: const Duration(seconds: 4));
            } catch (_) {}
            rethrow;
          }
        }
      }
    } finally {
      _motionLoop = false;
    }
  }

  Duration _bounded(Duration d) => d > const Duration(seconds: 2) ? const Duration(seconds: 2) : d;

  @override
  Future<void> drive(double speed, {Duration maxDuration = const Duration(milliseconds: 1200)}) async {
    _requireMotion();
    final gen = _stopGeneration;
    final (m1, m2) = config.toPorts(speed, speed);
    _log('drive M1=$m1 M2=$m2');
    if (gen != _stopGeneration) return;
    await _motion(m1, m2, _bounded(maxDuration).inMilliseconds / 1000);
  }

  /// פנייה במקום: ימינה = שמאל קדימה, ימין אחורה (כמו "Turn Center Right M1 30 M2 -30").
  @override
  Future<void> turn(double direction, {Duration maxDuration = const Duration(milliseconds: 1200)}) async {
    _requireMotion();
    final gen = _stopGeneration;
    final d = direction.clamp(-1, 1).toDouble();
    final (m1, m2) = config.toPorts(d, -d);
    _log('turn M1=$m1 M2=$m2');
    if (gen != _stopGeneration) return;
    await _motion(m1, m2, _bounded(maxDuration).inMilliseconds / 1000);
  }

  // ================= שלט מהיר (תוכנית נהיגה שרצה בבקר) =================
  bool _driverActive = false, _driverReady = false, driverUnsupported = false;
  int _driverAcks = 0, _driverMisses = 0;
  String? _driverCode;
  bool get fastMode => _driverActive && _driverReady;

  /// מפעיל את תוכנית הנהיגה (פעם אחת). מחזיר true אם השלט המהיר פעיל.
  Future<bool>? _driverStarting;
  Future<bool> ensureDriver() {
    if (fastMode) return Future.value(true);
    // כמה לחיצות מהירות — מפעילים את תוכנית הנהיגה פעם אחת בלבד (לא כמה העלאות במקביל)
    return _driverStarting ??= _startDriver().whenComplete(() => _driverStarting = null);
  }

  Future<bool> _startDriver() async {
    if (fastMode) return true;
    if (driverUnsupported || !_linked) return false;
    _requireMotion();
    _cancelProgram();
    _driverReady = false;
    _driverCode = M5Driver.program(M5Ports.led);
    _driverActive = true;
    try {
      await _exec(_driverCode!, timeout: const Duration(seconds: 6));
      final until = DateTime.now().add(const Duration(seconds: 2));
      while (!_driverReady && DateTime.now().isBefore(until)) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
    } catch (e) {
      _log('driver start failed: $e');
    }
    if (!_driverReady) {
      _driverActive = false;
      driverUnsupported = true;
      _log('שלט מהיר לא נתמך בבקר — חוזרים לשיטה הרגילה');
      return false;
    }
    _driverMisses = 0;
    _log('שלט מהיר פעיל');
    return true;
  }

  /// שולח שורה לתוכנית הנהיגה. בודק שהבקר עונה ("K"); אם לא — חוזרים לשיטה הרגילה.
  String? _dPending; // פקודת נהיגה שממתינה בתור — שולחים רק את האחרונה
  Future<void> _drv(String line) async {
    final before = _driverAcks;
    lastMotion = DateTime.now();
    if (line.startsWith('D,')) {
      final queued = _dPending != null;
      _dPending = line;
      if (queued) return; // כבר בתור — תישלח הגרסה העדכנית
      await _queued(() async {
        final l = _dPending;
        _dPending = null;
        if (l != null) await _sendNow('$l\n'.codeUnits);
      });
    } else {
      _dPending = null; // עצירה מבטלת נסיעה שעוד לא נשלחה
      await _send('$line\n'.codeUnits);
    }
    Future.delayed(const Duration(milliseconds: 800), () {
      if (!_driverActive) return;
      if (_driverAcks == before) {
        if (++_driverMisses >= 2) {
          _driverActive = false;
          _log('השלט המהיר לא עונה — חוזרים לשיטה הרגילה');
        }
      } else {
        _driverMisses = 0;
      }
    });
  }

  /// שלט: גלגלים (-1..1). מהיר אם אפשר, אחרת התוכנית הרגילה.
  Future<void> fastTank(double left, double right) async {
    _requireMotion();
    if (await ensureDriver()) {
      final (m1, m2) = config.toPortsRaw(left, right);
      return _drv('D,$m1,$m2');
    }
    return tank(left, right, maxDuration: const Duration(milliseconds: 2000));
  }

  Future<void> fastStop() async {
    if (fastMode) return _drv('S');
    return stop();
  }

  Future<void> fastBeep() async {
    if (fastMode) return _drv('B');
    return playSound(1047);
  }

  Future<void> fastLed(int code) async {
    if (fastMode) return _drv('L,$code');
    return setLedCode(code);
  }

  /// ג'ויסטיק: גלגל שמאל/ימין (-1..1) ביחס ישיר, מוגבל בזמן.
  Future<void> tank(double left, double right, {Duration maxDuration = const Duration(milliseconds: 1500)}) async {
    _requireMotion();
    final gen = _stopGeneration;
    final (m1, m2) = config.toPortsRaw(left, right);
    _log('joy M1=$m1 M2=$m2');
    if (gen != _stopGeneration) return;
    await _motion(m1, m2, _bounded(maxDuration).inMilliseconds / 1000);
  }

  // ---- תנועה מדויקת (מקודדים) ----
  /// נקרא אחרי שהתיקון הנלמד לפנייה השתנה — לשמור את ההגדרות.
  void Function()? onConfigLearned;

  /// "RKT:<בפועל>:<יעד>" מהבקר — לומדים כמה הרובוט ממשיך להסתובב מהתנופה, והפנייה הבאה מדויקת יותר.
  void _learnTurns(String out) {
    var changed = false;
    for (final m in RegExp(r'RKT:(\d+):(\d+)').allMatches(out)) {
      final a = double.parse(m.group(1)!), t = double.parse(m.group(2)!);
      if (config.learnTurn(a, t)) {
        changed = true;
        _log('פנייה: יעד ${t.round()}° גלגל, בפועל ${a.round()}° → תיקון תנופה ${config.turnLead.toStringAsFixed(1)}°');
      }
    }
    for (final m in RegExp(r'RKM:(-?\d+):(-?\d+):(\d+)').allMatches(out)) {
      final a = int.parse(m.group(1)!).abs(), b = int.parse(m.group(2)!).abs();
      turnByTime = a < 2 && b < 2;
      _log(turnByTime! ? 'פנייה לפי זמן (המקודדים לא זזו), יעד ${m.group(3)}° גלגל' : 'פנייה לפי מקודד: M1=$a° M2=$b°, יעד ${m.group(3)}°');
    }
    if (changed) onConfigLearned?.call();
  }

  /// איך נמדדה הפנייה האחרונה: true = לפי זמן (אין מקודד שעובד), false = לפי מקודד, null = עוד לא פנינו.
  bool? turnByTime;

  Future<ReplResult?> _precise(String call, Duration timeout, {String? program}) async {
    _requireMotion();
    _log('precise $call');
    final r = await _runMotionProgram(program ?? M5Motion.program(call), timeout);
    final err = r?.stderr ?? '';
    if (err.contains('KeyboardInterrupt')) return null; // נעצר באמצע בכוונה
    if (err.contains('NO_ENCODER')) throw Exception('למנוע אין מקודד — סיבוב לפי מעלות עובד רק עם מנוע BE-3581');
    if (err.contains('ENCODER_STALLED')) throw Exception('הגלגל לא זז (נתקע, או שאין לו מקודד)');
    if (err.trim().isNotEmpty) throw Exception('שגיאה בבקר: ${err.trim().split('\n').last}');
    return r;
  }

  /// פונקציית הפנייה כבר בזיכרון הבקר → פנייה מתחילה כמעט מיד, בלי להעלות אותה שוב.
  bool _turnLoaded = false;

  /// טוען מראש את פונקציית הפנייה (כשנכנסים למשחק עם רובוט מחובר). הרובוט לא זז.
  Future<void> prepareTurns() async {
    if (_turnLoaded || !_linked || !motionEnabled) return;
    final r = await _exec(M5Motion.turnPreload, waitForResult: true, gen: _stopGeneration);
    if (r != null && r.ok) _turnLoaded = true;
  }

  /// מריץ תוכנית שלמה בבקר ומחכה שתסתיים (רצף פעולות בתזמון מדויק — בלי השהיות בין צעדים).
  Future<void> runAndWait(String code, {Duration timeout = const Duration(seconds: 40)}) async {
    _requireMotion();
    _log('run program (${code.length} bytes)');
    final r = await _runMotionProgram(code, timeout);
    final err = r?.stderr ?? '';
    if (err.contains('NO_ENCODER')) throw Exception('למנוע אין מקודד — סיבוב לפי מעלות עובד רק עם מנוע BE-3581');
    if (err.trim().isNotEmpty && !err.contains('KeyboardInterrupt')) throw Exception('שגיאה בבקר: ${err.trim().split('\n').last}');
  }

  /// פנייה במקום במעלות (חיובי = ימינה). מחכה עד שהרובוט סיים.
  Future<void> turnDegrees(double deg) async {
    final gen = _stopGeneration;
    final call = M5Motion.turnCall(config, deg);
    final timeout = Duration(seconds: 12 + M5Motion.turnSeconds(M5Motion.turnSpeed(config), config.turnMotorDegrees(deg)).ceil());
    if (_turnLoaded) {
      final r = await _precise(call, timeout, program: M5Motion.turnShort(call));
      if (r == null || !r.stdout.contains('RKNEED')) return;
      _turnLoaded = false; // הבקר אותחל — מעלים שוב את הכול
      if (gen != _stopGeneration) return; // בינתיים עצרו
    }
    final r = await _precise(call, timeout, program: M5Motion.turnFull(call));
    if (r != null) _turnLoaded = true;
  }

  /// נסיעה ישרה מסונכרנת למרחק (ס״מ, שלילי = אחורה).
  Future<void> driveCm(double cm) => _precise(M5Motion.driveCmCall(config, cm), Duration(seconds: 8 + (cm.abs() / 5).round()));

  /// מנוע M1/M2 לפי מעלות (מנוע BE-3581 עם מקודד).
  Future<void> motorDegrees(int port, double deg) => _precise(M5Motion.motorDegCall(config, port, deg), const Duration(seconds: 15));

  /// נסיעה ישרה מסונכרנת לפי זמן.
  Future<void> driveSeconds(double s, {bool forward = true}) =>
      _precise(M5Motion.driveSecondsCall(config, s, forward: forward), Duration(seconds: 6 + s.ceil()));

  /// מנגינה ברמקול של הבקר.
  Future<void> playMelody(List<String> lines) => _exec('import rcu\n${lines.join('\n')}\n', timeout: const Duration(seconds: 30));

  /// בדיקת מנוע בודד (מסך בדיקות, גלגלים באוויר).
  Future<void> testMotor(int port, int speed, {double seconds = 1}) async {
    _requireMotion();
    final s = speed.clamp(-M5MotorConfig.maxSpeed, M5MotorConfig.maxSpeed);
    await _exec(M5Repl.timedMotors(port == 1 ? s : 0, port == 2 ? s : 0, seconds.clamp(0.1, 2)));
  }

  /// עצירה: קודמת לכל דבר. מבטלת פקודות שממתינות, קוטעת תוכנית ושולחת עצירה מלאה.
  @override
  Future<void> stop() async {
    _stopGeneration++;
    _driverActive = false;
    _timedUntil = DateTime.fromMillisecondsSinceEpoch(0);
    _cancelProgram(); // פנייה/רצף שרצים — משחררים את התור כדי שהעצירה תצא עכשיו ולא בסוף התוכנית
    if (!_linked) return;
    _log('STOP');
    _pendingMotion = null; // תנועה שחיכתה — מבוטלת
    // לא עוקפים את התור: שליחה במקביל מערבבת בייטים והבקר "לא עונה".
    // פקודות תנועה שממתינות מדלגות (gen), כך שהעצירה יוצאת מיד אחרי הפקודה הנוכחית.
    _programRunning = true; // מכריח Ctrl-C לפני תוכנית העצירה
    await _exec(M5Repl.stopAll, timeout: const Duration(seconds: 4));
  }

  @override
  Future<void> setLight(int r, int g, int b) => _exec(M5Repl.led(M5Repl.ledCode(r, g, b)));
  @override
  Future<void> playSound(int tone) => _exec(M5Repl.tone(tone.clamp(200, 4000), 200));
  /// טקסט על מסך הבקר: עברית → אותיות לד (אות אחר אות או מילה נעה), אנגלית → SetDisplayStr.
  Future<void> showText(String t, {bool scrolling = false, double seconds = 0.4}) =>
      _exec('import rcu\n${HebrewDisplay.autoLines(t, scrolling: scrolling, seconds: seconds).join('\n')}\n', timeout: const Duration(seconds: 10));

  // ================= ניתוק =================

  bool _reconnecting = false;

  Future<void> _lost() async {
    _driverActive = false;
    if (_opening != null || _reconnecting) return; // כבר מטפלים — לולאה אחת בלבד
    _char = null;
    _replReady = false;
    _programRunning = false;
    _cancelProgram(); // לא מחכים לתשובה מבקר שכבר לא מחובר
    onLinkLost?.call();
    if (_userClosed) return;
    _log('החיבור נותק — המנועים בבקר עוצרים בסוף התוכנית הנוכחית');
    final gen = ++_linkGen;
    const tries = 6;
    _reconnecting = true;
    try {
    for (var i = 0; i < tries; i++) {
      _set(LinkState.connecting, 'החיבור נותק. מתחברים מחדש (${i + 1}/$tries)…');
      await Future<void>.delayed(Duration(milliseconds: math.min(800 * (i + 1), 4000)));
      if (_userClosed || gen != _linkGen) return; // המשתמש ניתק או התחבר בעצמו
      try {
        // משחררים את החיבור הישן לגמרי לפני ניסיון חדש (אחרת אנדרואיד מחזיר timeout / canceled)
        try {
          await _device?.disconnect();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 600));
        await FlutterBluePlus.adapterState.where((s) => s == BluetoothAdapterState.on).first.timeout(const Duration(seconds: 5));
        await _openOnce();
        return;
      } catch (e) {
        _log('reconnect ${i + 1} failed: $e');
        try {
          await _device?.disconnect(); // משחררים חיבור תקוע לפני הניסיון הבא
        } catch (_) {}
      }
    }
    _set(LinkState.disconnected, 'הבקר נותק. לחצו "התחברות מחדש".');
    } finally {
      _reconnecting = false;
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await stop().timeout(const Duration(seconds: 3));
    } catch (_) {}
    _userClosed = true;
    await _rx?.cancel();
    await _conn?.cancel();
    try {
      await _device?.disconnect();
    } catch (_) {}
    _char = null;
    _set(LinkState.disconnected, 'Bluetooth נותק');
  }

  @override
  void dispose() {
    disconnect();
    _status.close();
  }
}
