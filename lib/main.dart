import 'dart:convert';
import 'auth/cloud_sync.dart';
import 'ui/errors_screen.dart';
import 'diagnostics/error_journal.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'dart:ui';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth/pin_store.dart';
import 'gesture_rules/gesture.dart';
import 'm5_protocol/m5_repl.dart';
import 'media/shared_library.dart';
import 'robot_transport/m5_ble_controller.dart';
import 'game_engine/actions.dart';
import 'game_engine/rules.dart';
import 'blocks/blocks.dart';
import 'voice/voice_commands.dart';
import 'vision/camera_rules.dart';
import 'ui/welcome_screen.dart';
import 'ui/theme.dart';

/// מצב משותף לאפליקציה.
class AppState extends ChangeNotifier {
  final PinStore pins;
  GestureMapping mapping = GestureMapping.standard;
  final M5BleController m5 = M5BleController();
  Player? current;
  /// נכנסו עם קוד מנהל (רואה ומוחק תוכניות של כולם).
  bool isAdmin = false;
  AppState(this.pins)
      : cloud = CloudSync(pins),
        shared = SharedLibrary(pins.prefs, CloudSync.publicKey);

  /// סנכרון תלמידים בין מכשירים (לפי קוד מוסד).
  final CloudSync cloud;

  /// מנגינות וציורי לד משותפים עם האתר קליקסכיף.
  final SharedLibrary shared;

  void setMapping(GestureMapping m) {
    mapping = m;
    notifyListeners();
  }

  /// הבקרים שהתחברו לאחרונה במכשיר הזה: (מזהה, שם), האחרון ראשון.
  List<(String, String)> get recentM5 => [
        for (final s in pins.prefs.getStringList('m5_recent_v1') ?? const <String>[])
          if (s.contains('|')) (s.substring(0, s.indexOf('|')), s.substring(s.indexOf('|') + 1)),
      ];

  /// הגדרות רובוט M5 נשמרות במכשיר. תנועה פיזית תמיד מתחילה כבויה.
  void loadM5() {
    final raw = pins.prefs.getString('m5_config_v2');
    if (raw != null) m5.config = M5MotorConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    m5.onConfigLearned = saveM5;
    m5.lastDeviceId = pins.prefs.getString('m5_last_id_v1');
    m5.lastDeviceName = pins.prefs.getString('m5_last_name_v1');
    m5.onRemember = (id, name) {
      pins.prefs.setString('m5_last_id_v1', id);
      pins.prefs.setString('m5_last_name_v1', name);
      // הבקרים האחרונים במכשיר הזה (כל מכשיר זוכר את שלו)
      final list = recentM5.where((e) => e.$1 != id).toList()..insert(0, (id, name));
      pins.prefs.setStringList('m5_recent_v1', [for (final e in list.take(4)) '${e.$1}|${e.$2}']);
    };
    final ports = pins.prefs.getString('m5_ports_v1');
    if (ports != null) M5Ports.fromJson(jsonDecode(ports) as Map<String, dynamic>);
  }

  Future<void> savePorts() => pins.prefs.setString('m5_ports_v1', jsonEncode(M5Ports.toJson()));

  Future<void> saveM5() => pins.prefs.setString('m5_config_v2', jsonEncode(m5.config.toJson()));

  // ---------- עיצוב בהיר/כהה ----------
  void loadTheme() => RK.light = pins.prefs.getBool('light_theme_v1') ?? false;

  Future<void> setLight(bool v) async {
    RK.light = v;
    notifyListeners();
    await pins.prefs.setBool('light_theme_v1', v);
  }

  // ---------- כללים של השחקן ----------
  RuleSet rulesFor(Player? p) {
    final raw = pins.prefs.getString('rules_v1_${p?.id ?? 'guest'}');
    if (raw != null) return RuleSet.decode(raw);
    // ברירת מחדל: המחוות שהמנהל הגדיר
    return RuleSet(rules: {
      for (final g in RuleSet.signs)
        g: [if (mapping.commandFor(g) != null) actionFromCommand(mapping.commandFor(g)!)],
    });
  }
  Future<void> saveRules(Player? p, RuleSet r) => pins.prefs.setString('rules_v1_${p?.id ?? 'guest'}', r.encode());

  // ---------- פעולות מותאמות לכרטיסים ----------
  Map<String, List<RobotAction>> get cardActions {
    try {
      final m = jsonDecode(pins.prefs.getString('card_actions_v1') ?? '{}') as Map<String, dynamic>;
      return {
        for (final e in m.entries)
          e.key: (e.value as List).map((n) => RobotAction.values.where((a) => a.name == n).firstOrNull).whereType<RobotAction>().toList(),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> setCardActions(String code, List<RobotAction>? actions) {
    final all = cardActions;
    if (actions == null || actions.isEmpty) {
      all.remove(code);
    } else {
      all[code] = actions.take(6).toList();
    }
    return pins.prefs.setString('card_actions_v1', jsonEncode({for (final e in all.entries) e.key: e.value.map((a) => a.name).toList()}));
  }

  /// תוכניות מתקדמות לכרטיסים (בלוקים). קודמות לפעולות הרגילות.
  Map<String, List<Block>> get cardPrograms {
    try {
      final m = jsonDecode(pins.prefs.getString('card_programs_v1') ?? '{}') as Map<String, dynamic>;
      return {
        for (final e in m.entries)
          e.key: (e.value as List).map((b) => Block.fromJson(b as Map<String, dynamic>)).toList(),
      };
    } catch (_) {
      return {};
    }
  }

  Future<void> setCardProgram(String code, List<Block>? p) {
    final all = cardPrograms;
    if (p == null || p.isEmpty) {
      all.remove(code);
    } else {
      all[code] = p;
    }
    return pins.prefs.setString('card_programs_v1', jsonEncode({for (final e in all.entries) e.key: e.value.map((b) => b.toJson()).toList()}));
  }

  /// מה עושות תנועות הגוף הנוספות (ידיים פתוחות/שלובות, הרמת רגל).
  static const poseMoveDefaults = {
    PoseMove.armsOpen: [RobotAction.spin],
    PoseMove.armsCrossed: [RobotAction.stop],
    PoseMove.rightLeg: [RobotAction.right],
    PoseMove.leftLeg: [RobotAction.left],
  };
  List<RobotAction> poseMoveActions(PoseMove m) {
    try {
      final j = jsonDecode(pins.prefs.getString('pose_moves_v1') ?? '{}') as Map<String, dynamic>;
      final l = j[m.name] as List?;
      if (l != null) return l.map((n) => RobotAction.values.where((a) => a.name == n).firstOrNull).whereType<RobotAction>().toList();
    } catch (_) {}
    return poseMoveDefaults[m]!;
  }

  Future<void> setPoseMoveActions(PoseMove m, List<RobotAction>? acts) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(pins.prefs.getString('pose_moves_v1') ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      j = {};
    }
    if (acts == null) {
      j.remove(m.name);
    } else {
      j[m.name] = acts.take(6).map((a) => a.name).toList();
    }
    return pins.prefs.setString('pose_moves_v1', jsonEncode(j));
  }

  /// מה עושים הצבעים הנוספים. רשימה ריקה = הצבע לא עושה כלום.
  static const extraColorDefaults = {
    ExtraColor.orange: [RobotAction.dance],
    ExtraColor.purple: [RobotAction.spin],
    ExtraColor.pink: [RobotAction.wave],
    ExtraColor.cyan: [RobotAction.backward],
    ExtraColor.white: <RobotAction>[],
    ExtraColor.black: <RobotAction>[],
  };
  List<RobotAction> extraColorActions(ExtraColor c) {
    try {
      final j = jsonDecode(pins.prefs.getString('extra_colors_v1') ?? '{}') as Map<String, dynamic>;
      final l = j[c.name] as List?;
      if (l != null) return l.map((n) => RobotAction.values.where((a) => a.name == n).firstOrNull).whereType<RobotAction>().toList();
    } catch (_) {}
    return extraColorDefaults[c]!;
  }

  Future<void> setExtraColorActions(ExtraColor c, List<RobotAction>? acts) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(pins.prefs.getString('extra_colors_v1') ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      j = {};
    }
    if (acts == null) {
      j.remove(c.name);
    } else {
      j[c.name] = acts.take(6).map((a) => a.name).toList();
    }
    return pins.prefs.setString('extra_colors_v1', jsonEncode(j));
  }

  /// מה עושות האצבעות (במצב יד).
  static const fingerDefaults = {
    FingerSign.thumb: [RobotAction.dance],
    FingerSign.pointer: [RobotAction.forward],
    FingerSign.pinky: [RobotAction.beep],
    FingerSign.two: [RobotAction.spin],
    FingerSign.three: [RobotAction.wave],
  };
  List<RobotAction> fingerActions(FingerSign f) {
    try {
      final j = jsonDecode(pins.prefs.getString('fingers_v1') ?? '{}') as Map<String, dynamic>;
      final l = j[f.name] as List?;
      if (l != null) return l.map((n) => RobotAction.values.where((a) => a.name == n).firstOrNull).whereType<RobotAction>().toList();
    } catch (_) {}
    return fingerDefaults[f]!;
  }

  Future<void> setFingerActions(FingerSign f, List<RobotAction>? acts) {
    Map<String, dynamic> j;
    try {
      j = jsonDecode(pins.prefs.getString('fingers_v1') ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      j = {};
    }
    if (acts == null) {
      j.remove(f.name);
    } else {
      j[f.name] = acts.take(6).map((a) => a.name).toList();
    }
    return pins.prefs.setString('fingers_v1', jsonEncode(j));
  }

  // ---------- מעקב אחרי כדור/קובייה ----------
  String get followColor => pins.prefs.getString('follow_color_v1') ?? 'auto';
  double? get followCustomHue => pins.prefs.getDouble('follow_hue_v1');
  bool get followBack => pins.prefs.getBool('follow_back_v1') ?? false;
  double get followDistance => pins.prefs.getDouble('follow_dist_v1') ?? 0.08;
  Future<void> setFollow({String? color, double? hue, bool? back, double? dist}) async {
    if (color != null) await pins.prefs.setString('follow_color_v1', color);
    if (hue != null) await pins.prefs.setDouble('follow_hue_v1', hue);
    if (back != null) await pins.prefs.setBool('follow_back_v1', back);
    if (dist != null) await pins.prefs.setDouble('follow_dist_v1', dist);
  }

  /// סוג סוללת הרובוט (לחישוב אחוזים).
  String get batteryType => pins.prefs.getString('battery_type_v1') ?? 'li2s';
  Future<void> setBatteryType(String t) => pins.prefs.setString('battery_type_v1', t);

  /// איפה מתנגנים צלילים ומנגינות של כללים וכרטיסים: 0 = טלפון ורובוט, 1 = רק טלפון, 2 = רק רובוט.
  int get soundTarget => pins.prefs.getInt('sound_target_v1') ?? 0;
  Future<void> setSoundTarget(int v) => pins.prefs.setInt('sound_target_v1', v);

  // ---------- פקודות קוליות ----------
  VoiceSettings get voice => VoiceSettings.decode(pins.prefs.getString('voice_v1'));
  Future<void> setVoice(VoiceSettings v) => pins.prefs.setString('voice_v1', v.encode());

  /// להציג את שם הכרטיס על מסך הבקר כשהוא מזוהה.
  bool get showCardNames => pins.prefs.getBool('card_names_on_m5_v1') ?? true;
  Future<void> setShowCardNames(bool v) => pins.prefs.setBool('card_names_on_m5_v1', v);

  // ---------- סוג הרובוט במסך: רכב או דמות ----------
  bool get humanoid => pins.prefs.getBool('figure_humanoid_v1') ?? true;
  Future<void> setHumanoid(bool v) => pins.prefs.setBool('figure_humanoid_v1', v);
}

late AppState app;
final appMessenger = GlobalKey<ScaffoldMessengerState>();
final appNavigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // שגיאה בבנייה של מסך → הודעה ברורה במקום מסך אפור
  ErrorWidget.builder = (details) => Material(
        color: const Color(0xFF0B1530),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: Text('אופס, משהו השתבש.\n\n${details.exceptionAsString()}',
                textDirection: TextDirection.rtl, style: TextStyle(color: RK.text, fontSize: 14)),
          ),
        ),
      );
  try {
    // טלפון: תמיד לאורך. טאבלט: כל הכיוונים (אנדרואיד 16 ממילא מתעלם מנעילה במסכים גדולים,
    // והטאבלטים בכיתה עומדים לרוב לרוחב) — המצלמה והזיהוי מסתובבים עם המסך.
    final view = PlatformDispatcher.instance.views.firstOrNull;
    // (אייפד נשאר לאורך: שם התצוגה מסובבת ידנית בכפתור ⟳)
    final tablet = defaultTargetPlatform == TargetPlatform.android && view != null && (view.physicalSize / view.devicePixelRatio).shortestSide >= 600;
    await SystemChrome.setPreferredOrientations(tablet ? DeviceOrientation.values : [DeviceOrientation.portraitUp]);
    app = AppState(await PinStore.open());
    try {
      app.loadM5();
      app.loadTheme();
    } catch (_) {}
    await app.pins.countAppOpen();
    app.cloud.sync(); // מושך את התלמידים מהענן ברקע
    // יומן תקלות קבוע: שגיאות אפליקציה + בקר; תקלה חוזרת → הצעה לשלוח לשיפור
    ErrorJournal.init(app.pins.prefs, '');
    PackageInfo.fromPlatform().then((i) => ErrorJournal.version = '${i.version}+${i.buildNumber}').catchError((_) => ErrorJournal.version);
    final prevFlutter = FlutterError.onError;
    FlutterError.onError = (d) {
      ErrorJournal.record(d.exceptionAsString(), category: 'app');
      prevFlutter?.call(d);
    };
    PlatformDispatcher.instance.onError = (e, st) {
      ErrorJournal.record('$e', category: 'app');
      return true;
    };
    ErrorJournal.onRecurring = (e) {
      appMessenger.currentState?.showSnackBar(SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('תקלה חוזרת (×${e.count}): ${e.message.length > 60 ? '${e.message.substring(0, 60)}…' : e.message}'),
        action: SnackBarAction(label: 'לשליחה לשיפור', onPressed: () => appNavigator.currentState?.push(MaterialPageRoute(builder: (_) => const ErrorsScreen()))),
      ));
    };
    runApp(const RobokeffApp());
  } catch (e, st) {
    runApp(_StartupError('$e\n$st'));
  }
}

class _StartupError extends StatelessWidget {
  final String error;
  const _StartupError(this.error);
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF0B1530),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: SelectableText('Aikeff לא הצליחה להיפתח. שלחו צילום מסך של ההודעה הזו:\n\n$error',
                  textDirection: TextDirection.rtl, style: TextStyle(color: RK.text, fontSize: 14)),
            ),
          ),
        ),
      );
}

class RobokeffApp extends StatelessWidget {
  const RobokeffApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) => MaterialApp(
      scaffoldMessengerKey: appMessenger,
      navigatorKey: appNavigator,
      title: 'Aikeff',
      debugShowCheckedModeBanner: false,
      locale: const Locale('he'),
      supportedLocales: const [Locale('he'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(),
      home: const WelcomeScreen(),
      ),
    );
  }
}
