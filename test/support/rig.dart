import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/auth/pin_store.dart';
import 'package:robokeff_ai_play/game_engine/rules.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/main.dart';
import 'package:robokeff_ai_play/ui/hand_magic_screen.dart';
import 'package:robokeff_ai_play/ui/theme.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';
import 'package:robokeff_ai_play/vision/vision_hub.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_m5.dart';

/// מהסימן שהמצלמה רואה ועד הבייטים שמגיעים לרובוט.
class FakeHub extends VisionHub {
  @override
  Future<void> start() async {}
}

const none = VisionResult(Gesture.none);

/// יד זקופה במרכז [cx] (כפי שהמצלמה הקדמית רואה, לפני שיקוף).
List<Pt> hand(double cx, {bool open = true}) {
  final p = List<Pt>.filled(21, Pt(cx, 0.6));
  p[0] = Pt(cx, 0.9);
  p[2] = Pt(cx - .06, .75);
  p[3] = Pt(cx - .05, .70);
  p[4] = open ? Pt(cx - .2, .55) : Pt(cx - .02, .63);
  for (var i = 0; i < 4; i++) {
    final x = cx - .06 + i * .05;
    p[5 + i * 4] = Pt(x, .62);
    p[6 + i * 4] = Pt(x, .5);
    p[7 + i * 4] = Pt(x, open ? .42 : .56);
    p[8 + i * 4] = Pt(x, open ? .34 : .66);
  }
  p[9] = Pt(cx, .6);
  return p;
}

VisionResult handFrame(double cx, {bool open = true}) {
  final lm = hand(cx, open: open);
  final f = classifyFingers(lm);
  return VisionResult(f != null ? Gesture.none : const HandClassifier().classify(lm), finger: f, hand: lm);
}

VisionResult faceFrame({double lean = 0, double pitch = 0, double yaw = 0}) => VisionResult(classifyFace(roll: lean, pitch: pitch, yaw: yaw));
VisionResult expr({double smile = 0, double l = 1, double r = 1}) => VisionResult(classifyExpression(smile: smile, leftEye: l, rightEye: r));

/// אדם מול המצלמה הקדמית (לא משוקף): צד שמאל שלו = x גדול.
VisionResult pose({Pt lw = const Pt(360, 390), Pt rw = const Pt(240, 390), Pt lk = const Pt(330, 520), Pt rk = const Pt(270, 520)}) {
  const ls = Pt(350, 200), rs = Pt(250, 200);
  final mv = classifyPoseMove({
    'ls': ls, 'rs': rs, 'lh': const Pt(330, 400), 'rh': const Pt(270, 400), 'lw': lw, 'rw': rw, 'lk': lk, 'rk': rk, 'la': const Pt(330, 640), 'ra': const Pt(270, 640),
  });
  return VisionResult(mv != null ? Gesture.none : classifyPose(lWrist: lw, rWrist: rw, lShoulder: ls, rShoulder: rs), poseMove: mv);
}

VisionResult color(int r, int g, int b) {
  final c = classifyColor(r, g, b);
  return VisionResult(colorToGesture(c), extraColor: c == CardColor.none ? classifyExtraColor(r, g, b) : null);
}

VisionResult ball(double cx, double area) => VisionResult(ballToGesture((cx, area)), ball: BallInfo(cx, area, 255, 0, 0));


/// מסך המשחק האמיתי + מצלמה מדומה + בקר מדומה. רץ בזמן אמת (LiveTestWidgetsFlutterBinding).
class Rig {
  final WidgetTester t;
  Rig(this.t);
  late FakeHub hub;
  late FakeM5 bot;

  Future<void> open(CameraMode mode, {RuleSet? rules}) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('flutter.baseflow.com/permissions/methods'), (c) async => c.method == 'requestPermissions' ? {1: 1} : 1);
    SharedPreferences.setMockInitialValues({'card_names_on_m5_v1': false});
    app = AppState(await PinStore.open());
    if (rules != null) await app.saveRules(null, rules);
    bot = FakeM5(app.m5);
    app.m5.batteryAt = DateTime.now(); // בלי קריאת סוללה באמצע הבדיקה
    hub = FakeHub();
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: HandMagicScreen(key: UniqueKey(), useM5: true, mode: mode, hub: hub)));
    for (var i = 0; i < 60 && !bot.turnInMemory; i++) {
      await t.pump(const Duration(milliseconds: 50)); // הטעינה מראש של הפנייה מסתיימת
    }
    await t.pump(const Duration(milliseconds: 60));
    bot.log.clear();
  }

  /// [n] מסגרות של מצלמה, אחת כל 80 אלפיות (כמו באפליקציה).
  Future<void> show(VisionResult r, int n, {VisionResult? first}) async {
    for (var i = 0; i < n; i++) {
      hub.addForTest(i == 0 && first != null ? first : r);
      await t.pump(const Duration(milliseconds: 80));
    }
  }

  /// מחכה שמשהו יופיע ביומן של הרובוט, בזמן שמראים [r].
  Future<void> showUntil(VisionResult r, bool Function() done, {int max = 60}) async {
    for (var i = 0; i < max && !done(); i++) {
      await show(r, 1);
    }
  }

  Future<void> close() async {
    await t.pumpWidget(const SizedBox());
    bot.dispose();
  }

  /// תנועות בלבד, בלי חזרות של אותה נסיעה.
  List<String> get moves {
    final out = <String>[];
    for (final l in bot.log) {
      if (l == 'done' || l == 'interrupted') continue;
      if (out.isNotEmpty && out.last == l && !l.startsWith('turn')) continue;
      out.add(l);
    }
    return out;
  }

  /// שלושת האירועים מהפנייה הראשונה והלאה.
  List<String> after(String what, int n) => bot.log.skipWhile((x) => x != what).take(n).toList();
}
