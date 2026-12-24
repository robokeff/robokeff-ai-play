import 'dart:io' show Platform;
import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:permission_handler/permission_handler.dart';

import '../blocks/blocks.dart';
import '../blocks/python.dart';
import '../blocks/runner.dart';
import '../game_engine/actions.dart';
import '../game_engine/hand_magic_game.dart';
import '../game_engine/rules.dart';
import '../gesture_rules/gesture.dart';
import '../gesture_rules/gesture_engine.dart';
import '../gesture_rules/program_watch.dart';
import '../main.dart';
import '../diagnostics/error_journal.dart';
import '../robot_transport/humanoid.dart';
import '../robot_transport/robot_controller.dart';
import '../vision/camera_rules.dart';
import '../vision/cards.dart';
import '../media/led_drawing.dart';
import '../media/melody.dart';
import '../media/tone_player.dart';
import '../m5_protocol/m5_repl.dart';
import '../vision/face_id.dart';
import '../vision/vision_hub.dart';
import '../voice/voice_commands.dart';
import '../voice/voice_listener.dart';
import 'cards_screen.dart';
import 'connect_screen.dart';
import 'm5_settings.dart';
import 'battery.dart';
import 'humanoid_painter.dart';
import 'joystick.dart';
import 'voice_screen.dart';
import 'rules_screen.dart';
import 'theme.dart';

class HandMagicScreen extends StatefulWidget {
  final bool useM5;
  final CameraMode mode;
  final bool startJoystick;
  /// לבדיקות: מקור זיהוי מדומה במקום מצלמה.
  final VisionHub? hub;
  const HandMagicScreen({super.key, required this.useM5, this.mode = CameraMode.hand, this.startJoystick = false, this.hub});
  @override
  State<HandMagicScreen> createState() => _HandMagicScreenState();
}

class _HandMagicScreenState extends State<HandMagicScreen> with WidgetsBindingObserver {
  final robot = VirtualRobot();
  late final game = HandMagicGame(robot);
  late final tracker = widget.hub ?? VisionHub();
  late GestureEngine engine;
  late CameraMode _mode = widget.mode;
  // דמות אדם
  final human = Humanoid();
  bool _figure = app.humanoid;
  double _figStarX = 0.78;
  int _figScore = 0;
  final _rnd = math.Random();
  // כללים של הילד
  late RuleSet _rules = app.rulesFor(app.current);
  Gesture _ruleCandidate = Gesture.none;
  int _ruleCount = 0;
  Gesture _fired = Gesture.none;
  // חלון המצלמה הצף
  Offset? _camPos;
  // צבע הרובוט (מצב צבעים) והכדור (מצב כדור) ומסגרת הפנים
  Color _robotColor = RK.blue;
  BallInfo? _ball;
  Rect? _faceBox;
  Map<String, Pt>? _pose;
  int? _seenColor; // הצבע שמזוהה עכשיו (להנפשה במצלמה)
  int? _lastLed;
  double _camScale = 0.42; // חלק מרוחב המסך
  late bool _camOpen = !widget.startJoystick;
  /// הרובוט האמיתי מקבל פקודות בכל מצב — כל עוד הבקר מחובר (גם מהשלט ומהרובוט הווירטואלי).
  bool get _m5 => widget.useM5 || app.m5.isConnected;
  bool _camStarted = false;
  // ג'ויסטיק
  late bool _joy = widget.startJoystick;
  Offset _joyV = Offset.zero;
  DateTime _joySent = DateTime.fromMillisecondsSinceEpoch(0);
  (int, int)? _joyLast;
  // פקודות קוליות
  final _voice = VoiceListener();
  bool _voiceOn = false;
  String _voiceHeard = '';
  String? _lastVoice;
  // תוכנית בלוקים (כלל/כרטיס מתקדם)
  BlockRunner? _blockRunner;
  Offset _camShown = Offset.zero; // המיקום שמוצג בפועל (אחרי הגבלה למסך)
  double _screenW = 400;
  String _detail = '';
  StreamSubscription<VisionResult>? _handSub;
  Timer? _loop;
  DateTime _lastTick = DateTime.now();
  List<Pt>? _hand;
  Gesture _gesture = Gesture.none;
  String? _cameraError;
  String? _m5Note;
  String? _toast;
  bool _emergency = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    engine = GestureEngine(mapping: _rules.toMapping(), onCommand: _onCommand, stableFrames: 6);
    app.m5.onLinkLost = () => engine.forceStop(DateTime.now());
    tracker.preferBack = app.followBack && widget.mode == CameraMode.ball;
    tracker.targetHue = _followHue;
    if (!widget.startJoystick) _startCamera();
    WidgetsBinding.instance.addPostFrameCallback((_) => _warmDriver());
    _loop = Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
  }

  Future<void> _startCamera() async {
    _camStarted = true;
    final perm = await Permission.camera.request();
    if (!perm.isGranted) {
      setState(() => _cameraError = 'צריך אישור למצלמה כדי לשחק עם הידיים. אפשר בינתיים לשחק עם הכפתורים.');
      return;
    }
    try {
      tracker.setMode(_mode);
      await tracker.start();
      tracker.faceProfiles = _faces;
      _handSub = tracker.results.listen((r) {
        // "מי זה?" — אוספים דגימות בזמן לימוד פנים חדשות
        if (_mode == CameraMode.faceId && _enrollName != null && r.faceVec != null) _addEnrollSample(r.faceVec!);
        _hand = r.hand;
        _detail = r.detail;
        _pose = (_mode == CameraMode.pose || _mode == CameraMode.jump) ? r.pose : null; // שלד — גם בקפיצה
        if (_mode == CameraMode.pose) _onPoseMove(r.poseMove);
        if (_mode == CameraMode.hand) _onFinger(r.finger);
        if (_mode == CameraMode.color) _onExtraColor(r.extraColor);
        if (_mode == CameraMode.jump) {
          // קפיצה = דהירה קצרה, ישירות (אירוע חד־פעמי ולא מחווה מתמשכת)
          if (r.jumped && !_emergency) {
            if (_figure) {
              human.play(RobotAction.jump);
            } else {
              robot.drive(1, maxDuration: const Duration(milliseconds: 700));
            }
            if (_m5) _sendJump();
            _gesture = Gesture.openHand;
          } else {
            _gesture = Gesture.none;
          }
          return;
        }
        _ball = _mode == CameraMode.ball ? r.ball : null;
        if (_ball != null) _ballSeenAt = DateTime.now();
        _faceBox = (_mode == CameraMode.face || _mode == CameraMode.expressions || _mode == CameraMode.faceId) ? r.faceBox : null;
        if (_mode == CameraMode.color && r.shownColor != null) _paintRobot(r.shownColor!);
        _seenColor = _mode == CameraMode.color
            ? (r.shownColor ?? (r.extraColor != null ? extraColorArgb[r.extraColor!] : null))
            : null;
        // הדמות מחקה ידיים (מצב גוף) וראש (מצב פנים)
        human.mimicL = _figure && _mode == CameraMode.pose ? r.armL : null;
        human.mimicR = _figure && _mode == CameraMode.pose ? r.armR : null;
        human.mimicHead = _figure && _mode == CameraMode.face ? r.headTilt : null;
        final custom = r.card != null ? app.cardActions[r.card!.code] : null;
        final cardProg = r.card != null ? app.cardPrograms[r.card!.code] : null;
        if (r.card != null) {
          if (_m5 && app.showCardNames && !_programRunning) app.m5.showText(r.card!.name, seconds: 0.25).catchError((_) {});
          if (cardProg != null && cardProg.isNotEmpty) {
            _runBlocks(cardProg, r.card!.name);
          } else if (custom != null && custom.isNotEmpty) {
            _runActions(custom, r.card!.name); // הפעולות שהילד קבע לכרטיס
          } else if (r.card!.isProgram) {
            _runCard(r.card!);
          }
        }
        // כרטיס עם פעולות מותאמות — לא מפעילים את התנועה הרגילה שלו
        final hasCustom = _mode == CameraMode.cards &&
            _lastCardCode != null &&
            ((app.cardActions[_lastCardCode!]?.isNotEmpty ?? false) || (app.cardPrograms[_lastCardCode!]?.isNotEmpty ?? false));
        if (r.card != null) _lastCardCode = r.card!.code;
        _gesture = hasCustom ? Gesture.none : r.gesture;
        if (_programRunning) return _watchProgram(_gesture); // תוכנית רצה — רק "עצור" נכנס
        if (_mode == CameraMode.ball && _follow) return; // במעקב: ההיגוי הרציף שולט (לא המחוות)
        _feed(_gesture);
      });
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _cameraError = 'המצלמה לא נפתחה: $e');
    }
  }

  /// מעביר סימן למנוע; סימן עם כלל של "תוכנית" מופעל פעם אחת כשהוא יציב.
  void _feed(Gesture g) {
    if (g == _ruleCandidate) {
      _ruleCount++;
    } else {
      _ruleCandidate = g;
      _ruleCount = 1;
    }
    final isProgram = g != Gesture.none && !_rules.isContinuous(g) && (_rules.effective(g).isNotEmpty || _rules.programFor(g) != null);
    if (_ruleCount >= engine.stableFrames && g != _fired) {
      _fired = g;
      final prog = _rules.programFor(g);
      if (prog != null) {
        _runBlocks(prog, signName(g, _mode.name));
      } else if (isProgram) {
        _runActions(_rules.effective(g), signName(g, _mode.name));
      }
    }
    engine.feed(isProgram ? Gesture.none : g, DateTime.now());
  }

  // ---- סימנים בזמן שפעולה שלמה רצה ----
  final _watch = ProgramWatch();

  /// מתחילה פעולה שלמה. [keepSign]: הפעולה באה מהסימן שמחזיקים עכשיו (פנייה של 90°) — שלא תחזור על עצמה.
  void _beginProgram({bool keepSign = false}) {
    _programRunning = true;
    _watch.start(_gesture);
    if (!keepSign) engine.reset();
  }

  void _watchProgram(Gesture g) {
    if (g != Gesture.none) engine.touch(DateTime.now());
    // במצב גוף "ידיים למטה" זו העמידה הרגילה אחרי כל תנועה — לא קוטעים בגללה. לעצור באמצע: ידיים שלובות.
    final isStop = engine.mapping.commandFor(g) == RobotCommand.stop && !(_mode == CameraMode.pose && g == Gesture.fist);
    final wasReleased = _watch.released;
    if (_watch.feed(g, isStop: isStop)) {
      _stopAll('✋ עצור');
      return;
    }
    if (_watch.released && !wasReleased) {
      engine.reset(); // הורידו את הסימן — מותר להראות אותו שוב
      _fired = Gesture.none;
    }
  }

  /// הרובוט נצבע בצבע שמראים; ברובוט M5 גם הנורה מתחלפת (רק כשהצבע משתנה).
  void _paintRobot(int argb) {
    _robotColor = Color(argb);
    final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
    final code = r > g && r > b ? 1 : (g > b ? 2 : 3);
    if (_m5 && code != _lastLed && !_programRunning) {
      _lastLed = code;
      app.m5.setLight(r, g, b).catchError((_) {});
    }
  }

  Future<void> _openRules() async {
    engine.forceStop(DateTime.now());
    await Navigator.push(context, MaterialPageRoute(builder: (_) => RulesScreen(mode: _mode)));
    if (!mounted) return;
    setState(() {
      _rules = app.rulesFor(app.current);
      _fired = Gesture.none;
      engine = GestureEngine(mapping: _rules.toMapping(), onCommand: _onCommand, stableFrames: 6);
    });
  }

  void _toast2(String t) {
    _toast = t;
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  void _tick() {
    final now = DateTime.now();
    final dt = now.difference(_lastTick);
    _lastTick = now;
    if (!_programRunning) engine.tick(now); // פעולה שלמה נעצרת לבד; עצירה מאוחרת של התנועה הקודמת הייתה קוטעת אותה
    _joyTick();
    _nonStopTick();
    _followTick();
    _exprTick();
    if (_figure) {
      final e = human.step(dt);
      if (e == 'edge') _toast2('הסתובבתי!');
      if ((human.x - _figStarX).abs() < 0.05 && human.jumpY < 0.5) {
        _figScore++;
        do {
          _figStarX = Humanoid.minX + _rnd.nextDouble() * (Humanoid.maxX - Humanoid.minX);
        } while ((_figStarX - human.x).abs() < 0.25);
        _toast2('⭐ כוכב!');
      }
      if (mounted) setState(() {});
      return;
    }
    final ev = game.update(dt);
    if (ev != null) {
      _toast = switch (ev) { 'star' => '⭐ כוכב!', 'level' => 'עלית לשלב ${game.level}!', _ => 'הסתובבתי!' };
      Future.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _toast = null);
      });
    }
    if (mounted) setState(() {});
  }

  /// פקודות עם מגבלת זמן: כל פקודה תקפה ל-1.2 שניות ומתרעננת כל עוד המחווה נשמרת.
  void _onCommand(RobotCommand cmd, {required bool refresh}) {
    if (_emergency && cmd != RobotCommand.stop) return;
    if (_nonStop != null) {
      final explicitStop = cmd == RobotCommand.stop && _gesture != Gesture.none;
      if (cmd != RobotCommand.stop || explicitStop) {
        _cancelNonStop();
      } else {
        return; // היד יצאה מהתמונה — ממשיכים לנסוע עד שמראים עצירה
      }
    }
    // ברובוט האמיתי: סימן "ימינה"/"שמאלה" = פנייה אחת של 90°, גם אם מורידים את היד מיד. לפנייה נוספת מראים שוב.
    // (כדור: היגוי רציף לעבר הכדור, לכן שם הפנייה נמשכת כל עוד הוא בצד)
    if ((cmd == RobotCommand.turnLeft || cmd == RobotCommand.turnRight) && _mode != CameraMode.ball && _m5 && app.m5.isConnected) {
      if (!refresh) {
        _runActions([cmd == RobotCommand.turnLeft ? RobotAction.left90 : RobotAction.right90], signName(_gesture, _mode.name), keepSign: true);
      }
      return;
    }
    const d = Duration(milliseconds: 1200);
    if (_figure) {
      switch (cmd) {
        case RobotCommand.forward:
          human.walk(0, max: d);
        case RobotCommand.backward:
          human.walkBack(max: d);
        case RobotCommand.stop:
          human.stand();
        case RobotCommand.turnLeft:
          human.walk(-1, max: d);
        case RobotCommand.turnRight:
          human.walk(1, max: d);
      }
      if (_m5) _m5Continuous(cmd, refresh);
      return;
    }
    switch (cmd) {
      case RobotCommand.forward:
        robot.drive(0.8, maxDuration: d);
      case RobotCommand.backward:
        robot.drive(-0.8, maxDuration: d);
      case RobotCommand.stop:
        robot.stop();
      case RobotCommand.turnLeft:
        robot.turn(-1, maxDuration: d);
      case RobotCommand.turnRight:
        robot.turn(1, maxDuration: d);
    }
    if (_m5) _m5Continuous(cmd, refresh);
  }

  DateTime _lastM5Send = DateTime.fromMillisecondsSinceEpoch(0);
  static const _m5Pulse = Duration(milliseconds: 2000);

  /// תנועה מתמשכת ברובוט האמיתי: כל פקודה רצה בבקר 2 שניות ונעצרת לבד.
  /// כשמחזיקים את אותה מחווה — מחדשים רק לקראת הסוף, לא כל חצי שנייה.
  void _m5Continuous(RobotCommand cmd, bool refresh) {
    final now = DateTime.now();
    if (refresh && now.difference(_lastM5Send) < const Duration(milliseconds: 1500)) return;
    _lastM5Send = now;
    _sendToM5(cmd);
  }

  Future<void> _sendToM5(RobotCommand cmd) async {
    try {
      switch (cmd) {
        case RobotCommand.forward:
          await app.m5.drive(1, maxDuration: _m5Pulse);
        case RobotCommand.backward:
          await app.m5.drive(-1, maxDuration: _m5Pulse);
        case RobotCommand.stop:
          await app.m5.stop();
        case RobotCommand.turnLeft:
          await app.m5.turn(-1, maxDuration: _m5Pulse);
        case RobotCommand.turnRight:
          await app.m5.turn(1, maxDuration: _m5Pulse);
      }
    } on PendingHardwareVerification {
      _m5Note ??= 'הבקר מחובר, אבל "הרובוט האמיתי זז" כבוי. לוחצים "להפעיל רובוט" למעלה.';
    } catch (e) {
      _m5Note = 'הרובוט החזיר שגיאה: $e';
    }
  }

  bool _programRunning = false;
  String? _lastCardCode;
  int _programToken = 0;

  /// מריץ תוכנית של כרטיס על הרובוט הווירטואלי ועל M5. עצירת חירום מבטלת.
  Future<void> _runCard(RobotCard card) async {
    if (_emergency || _programRunning) return;
    final token = ++_programToken;
    setState(() {
      _beginProgram();
      _toast = '${card.name}!';
    });
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _toast = null);
    });
    // ברובוט האמיתי: כל הכרטיס נשלח כתוכנית אחת (פניות בזווית מדויקת). במסך — אנימציה במקביל.
    final robotJob = _m5 && app.m5.isConnected
        ? _robotProgram(BlockPython(app.m5.config).compileSteps(card.steps, beep: card.beep), card.name, token)
        : null;
    for (final step in card.steps) {
      if (token != _programToken || !mounted) break;
      final d = Duration(milliseconds: step.ms);
      if (_figure) {
        switch (step.cmd) {
          case RobotCommand.forward:
            human.walk(0, max: d);
          case RobotCommand.backward:
            human.walkBack(max: d);
          case RobotCommand.turnLeft:
            human.walk(-1, max: d);
          case RobotCommand.turnRight:
            human.walk(1, max: d);
          case RobotCommand.stop:
            human.stand();
        }
        await Future<void>.delayed(d);
        continue;
      }
      switch (step.cmd) {
        case RobotCommand.forward:
          robot.drive(step.speed, maxDuration: d);
        case RobotCommand.backward:
          robot.drive(-step.speed, maxDuration: d);
        case RobotCommand.turnLeft:
          robot.turn(-step.speed, maxDuration: d);
        case RobotCommand.turnRight:
          robot.turn(step.speed, maxDuration: d);
        case RobotCommand.stop:
          robot.stop();
      }
      await Future<void>.delayed(d);
    }
    if (token != _programToken) return; // נעצר או הוחלף
    robot.stop();
    human.stand();
    await robotJob; // הרובוט האמיתי מסיים בקצב שלו
    if (token != _programToken) return;
    if (mounted) setState(() => _programRunning = false);
  }

  /// מריץ רצף פעולות שהילד בחר (כלל ברמה 1 או 2) על הדמות/הרכב ועל M5.
  Future<void> _runActions(List<RobotAction> acts, String sign, {bool preempt = false, bool keepSign = false}) async {
    if (_emergency || acts.isEmpty) return;
    _cancelNonStop(); // פעולה חדשה מחליפה נסיעה בלי הגבלה
    // פקודה קולית מחליפה את מה שרץ (הבקר קוטע את התוכנית הקודמת) — לא מתעלמים ממנה
    if (_programRunning && !preempt) return;
    // רצף שמתחיל ב"בלי הגבלה" — פשוט נוסעים עד עצירה
    if (nonStopActions.containsKey(acts.first)) {
      _startNonStop(nonStopActions[acts.first]!);
      return;
    }
    final token = ++_programToken;
    setState(() {
      _beginProgram(keepSign: keepSign);
      _toast = acts.map((a) => actionInfo[a]!.name).join(' ← ');
    });
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _toast = null);
    });
    // ברובוט האמיתי: כל הרצף נשלח כתוכנית אחת שרצה בבקר בתזמון מדויק (שליחה צעד-צעד מאחרת
    // ומקבלת "עצור" לפני שהצעד מספיק לקרות). במסך — אנימציה במקביל.
    final robotActs = acts.takeWhile((a) => !nonStopActions.containsKey(a)).toList();
    Future<bool>? robotJob;
    if (_m5 && app.m5.isConnected && robotActs.isNotEmpty) {
      if (robotActs.length == 1 && blockTurns.containsKey(robotActs.single)) {
        robotJob = _robotRun(() => app.m5.turnDegrees(blockTurns[robotActs.single]!), sign, token); // פנייה בודדת — מתחילה מהר יותר
      } else {
        final code = BlockPython(app.m5.config).compile([for (final a in robotActs) Block(BlockType.action, action: a)]);
        robotJob = _robotProgram(code, sign, token);
      }
    }
    final perStep = _m5 && robotJob == null; // רק אם אין חיבור לתוכנית שלמה
    RobotCommand? thenNonStop;
    for (final a in acts) {
      if (token != _programToken || !mounted) break;
      if (nonStopActions.containsKey(a)) {
        thenNonStop = nonStopActions[a];
        break;
      }
      final info = actionInfo[a]!;
      if (a == RobotAction.beep && perStep) app.m5.playSound(1047).catchError((_) {});
      // פנייה במעלות / נסיעה ישרה מסונכרנת: ברובוט — תוכנית מדויקת (מקודדים); במסך — אנימציה
      final precise = perStep && (preciseTurns.containsKey(a) || a == RobotAction.straightSync);
      if (precise) {
        final job = preciseTurns.containsKey(a) ? app.m5.turnDegrees(preciseTurns[a]!) : app.m5.driveSeconds(2);
        if (_figure) {
          human.play(a);
        } else {
          for (final st in info.carSteps) {
            final d = Duration(milliseconds: st.ms);
            st.cmd == RobotCommand.forward
                ? robot.drive(st.speed, maxDuration: d)
                : robot.turn(st.cmd == RobotCommand.turnLeft ? -st.speed : st.speed, maxDuration: d);
          }
        }
        try {
          await job;
        } on PendingHardwareVerification {
          _m5Note ??= 'הבקר מחובר, אבל "הרובוט האמיתי זז" כבוי. לוחצים "להפעיל רובוט" למעלה.';
        } catch (e) {
          if (mounted) setState(() => _m5Note = 'הרובוט החזיר שגיאה: $e');
        }
        continue;
      }
      if (_figure) {
        human.play(a);
        if (perStep) _sendStepsInOrder(info.carSteps, token); // לפי הסדר, לא בבת אחת
        await Future<void>.delayed(Duration(milliseconds: info.ms));
      } else {
        for (final st in info.carSteps) {
          if (token != _programToken || !mounted) break;
          final d = Duration(milliseconds: st.ms);
          switch (st.cmd) {
            case RobotCommand.forward:
              robot.drive(st.speed, maxDuration: d);
            case RobotCommand.backward:
              robot.drive(-st.speed, maxDuration: d);
            case RobotCommand.turnLeft:
              robot.turn(-st.speed, maxDuration: d);
            case RobotCommand.turnRight:
              robot.turn(st.speed, maxDuration: d);
            case RobotCommand.stop:
              robot.stop();
          }
          if (perStep) _sendStep(st, d);
          await Future<void>.delayed(d);
        }
      }
    }
    // מחכים שהרובוט האמיתי יסיים את התוכנית (היא נעצרת לבד בסוף)
    if (robotJob != null) {
      final ok = await robotJob;
      if (ok && preempt && token == _programToken) _toast2('🤖 ✓');
    }
    if (thenNonStop != null && token == _programToken) {
      if (mounted) setState(() => _programRunning = false);
      _startNonStop(thenNonStop);
      return;
    }
    if (token != _programToken) return; // פקודה חדשה החליפה אותנו — היא תסיים בעצמה
    robot.stop();
    human.stand();
    if (perStep) _sendToM5(RobotCommand.stop);
    if (mounted) setState(() => _programRunning = false);
  }

  /// שולח לרובוט תוכנית שלמה ומחכה שתסתיים. true = בוצעה. השגיאות מוצגות כאן.
  Future<bool> _robotProgram(String code, String sign, int token, {Duration timeout = const Duration(seconds: 45)}) =>
      _robotRun(() => app.m5.runAndWait(code, timeout: timeout), sign, token);

  Future<bool> _robotRun(Future<void> Function() job, String sign, int token) async {
    try {
      await job();
      return true;
    } on PendingHardwareVerification {
      _m5Note = 'הבקר מחובר, אבל "הרובוט האמיתי זז" כבוי. לוחצים "להפעיל רובוט" למעלה.';
      if (mounted) _toast2('🤖 "הרובוט האמיתי זז" כבוי');
    } catch (e) {
      ErrorJournal.record('פעולה ($sign) לא בוצעה ברובוט: $e', category: 'voice');
      if (mounted && token == _programToken) {
        setState(() => _m5Note = 'הרובוט לא ביצע: $e');
        _toast2('🤖 לא בוצע: $e');
      }
    }
    return false;
  }

  Future<void> _sendStepsInOrder(List<CardStep> steps, int token) async {
    for (final st in steps) {
      if (token != _programToken || !mounted) return;
      final d = Duration(milliseconds: st.ms);
      _sendStep(st, d);
      await Future<void>.delayed(d);
    }
  }

  Future<void> _sendStep(CardStep step, Duration d) async {
    try {
      switch (step.cmd) {
        case RobotCommand.forward:
          await app.m5.drive(step.speed, maxDuration: d);
        case RobotCommand.backward:
          await app.m5.drive(-step.speed, maxDuration: d);
        case RobotCommand.turnLeft:
          await app.m5.turn(-step.speed, maxDuration: d);
        case RobotCommand.turnRight:
          await app.m5.turn(step.speed, maxDuration: d);
        case RobotCommand.stop:
          await app.m5.stop();
      }
    } on PendingHardwareVerification {
      _m5Note ??= 'הבקר מחובר, אבל "הרובוט האמיתי זז" כבוי. לוחצים "להפעיל רובוט" למעלה.';
    } catch (_) {}
  }

  Future<void> _sendJump() async {
    try {
      await app.m5.drive(1, maxDuration: const Duration(milliseconds: 700));
    } on PendingHardwareVerification {
      _m5Note ??= 'הבקר מחובר, אבל "הרובוט האמיתי זז" כבוי. לוחצים "להפעיל רובוט" למעלה.';
    } catch (_) {}
  }

  void _setMode(CameraMode m) {
    if (m != CameraMode.ball && _follow) _setFollow(false);
    _programToken++;
    _programRunning = false;
    _blockRunner?.cancel();
    engine.forceStop(DateTime.now());
    robot.stop();
    human.stand();
    human.mimicL = human.mimicR = human.mimicHead = null;
    _fired = Gesture.none;
    _ball = null;
    _faceBox = null;
    _pose = null;
    if (m != CameraMode.color) _robotColor = RK.blue;
    if (_m5) _sendToM5(RobotCommand.stop);
    setState(() {
      _mode = m;
      _hand = null;
      _gesture = Gesture.none;
      _detail = '';
    });
    tracker.setMode(m);
  }

  // ================= תוכנית בלוקים לכלל/כרטיס =================

  /// מריץ תוכנית מתקדמת: בטלפון על הדמות/הרכב, וברובוט כקוד Python שרץ בבקר.
  Future<void> _runBlocks(List<Block> blocks, String label) async {
    if (_emergency || _programRunning || blocks.isEmpty) return;
    final token = ++_programToken;
    setState(() {
      _beginProgram();
      _toast = '🧩 $label';
    });
    Future.delayed(const Duration(milliseconds: 1400), () {
      if (mounted && _toast == '🧩 $label') setState(() => _toast = null);
    });
    final target = app.soundTarget; // 0 שניהם, 1 טלפון, 2 רובוט
    Future<bool>? robotJob;
    if (_m5 && app.m5.isConnected) {
      final robotBlocks = target == 1 ? withoutSound(blocks) : blocks;
      robotJob = _robotProgram(BlockPython(app.m5.config).compile(robotBlocks), label, token, timeout: const Duration(seconds: 90));
    }
    final runner = BlockRunner(_GameHost(this, phoneSound: target != 2), maxTime: const Duration(seconds: 60));
    _blockRunner = runner;
    await runner.run(blocks);
    if (!mounted || token != _programToken) return; // נעצר או הוחלף
    robot.stop();
    human.stand();
    await robotJob; // הרובוט האמיתי מסיים בקצב שלו (פנייה מדויקת ארוכה מהאנימציה)
    if (!mounted || token != _programToken) return;
    setState(() => _programRunning = false);
  }

  void _setRobotColor(Color c) => setState(() => _robotColor = c);

  // ================= הבעות פנים: תמונה במסך + ציור על הבקר =================
  static final _exprPics = <Gesture, (String, String, LedDrawing)>{
    Gesture.none: ('😐', 'פנים רגילות', LedDrawing.fromRows('רגיל', '0000000/0100010/0000000/0111110/0000000')),
    Gesture.openHand: ('😄', 'חיוך!', LedDrawing.fromRows('חיוך', '0000000/0100010/0000000/1000001/0111110')),
    Gesture.fist: ('😴', 'עיניים עצומות', LedDrawing.fromRows('ישן', '0000000/1110111/0000000/0011100/0000000')),
    Gesture.handLeft: ('😉', 'קריצה', LedDrawing.fromRows('קריצה', '0000000/1110010/0000000/1000001/0111110')),
    Gesture.handRight: ('😉', 'קריצה', LedDrawing.fromRows('קריצה', '0000000/0100111/0000000/1000001/0111110')),
  };
  Gesture? _exprShown;
  Gesture? _exprCand;
  int _exprCount = 0;

  bool get _faceSeen => _mode == CameraMode.expressions && _cameraError == null && !_detail.contains('לא רואים');

  /// ההבעה שמוצגת מתחלפת רק אחרי כמה פריימים יציבים, ואז גם נשלחת לבקר.
  void _exprTick() {
    if (_mode != CameraMode.expressions || !_faceSeen || _programRunning) return;
    final g = _gesture;
    if (g != _exprCand) {
      _exprCand = g;
      _exprCount = 0;
    }
    if (++_exprCount < 4 || g == _exprShown) return;
    _exprShown = g;
    if (_m5 && app.m5.isConnected) {
      app.m5.runProgram('import rcu\n${_exprPics[g]!.$3.python(3)}\n').catchError((_) {});
    }
  }

  Widget _exprCard() {
    final pic = _exprPics[_exprShown ?? Gesture.none]!;
    return Positioned(
      top: 10,
      left: 10,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: Container(
          key: ValueKey(pic.$2 + (_exprShown?.name ?? '')),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 10)],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(pic.$1, style: const TextStyle(fontSize: 64)),
            Text(pic.$2, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF14213D))),
            const SizedBox(height: 6),
            _MiniMatrix(pic.$3),
          ]),
        ),
      ),
    );
  }

  // ================= מעקב אחרי כדור / קובייה בצבע =================
  bool _follow = false;
  DateTime _ballSeenAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _followSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _followStopped = true;
  late String _followColor = app.followColor;

  double? get _followHue => _followColor == 'custom' ? app.followCustomHue : followColors[_followColor]?.$2;

  void _applyFollowColor() => tracker.targetHue = _followHue;

  Future<void> _setFollow(bool on) async {
    setState(() => _follow = on);
    engine.forceStop(DateTime.now());
    if (on) {
      _applyFollowColor();
      if (app.m5.isConnected) app.m5.ensureDriver().catchError((_) => false); // שלט מהיר = תגובה מהירה
    } else {
      robot.stop();
      if (_m5) app.m5.fastStop().catchError((_) {});
    }
  }

  void _followTick() {
    if (!_follow || _mode != CameraMode.ball || _emergency) return;
    final now = DateTime.now();
    final b = _ball;
    final seen = b != null && now.difference(_ballSeenAt) < const Duration(milliseconds: 700);
    if (!seen) {
      if (!_followStopped) {
        _followStopped = true;
        robot.stop();
        if (_m5) app.m5.fastStop().catchError((_) {});
      }
      return;
    }
    // מה שרואים על המסך: במצלמה קדמית התמונה משוקפת
    final cx = tracker.frontCamera ? 1 - b.cx : b.cx;
    final (l, r) = followDrive(cx, b.area, targetArea: app.followDistance);
    // רובוט במסך
    if ((l - r).abs() > 0.3) {
      robot.turn(((l - r) / 2).clamp(-1, 1).toDouble(), maxDuration: const Duration(milliseconds: 300));
    } else if ((l + r).abs() > 0.05) {
      robot.drive(((l + r) / 2).clamp(-1, 1).toDouble(), maxDuration: const Duration(milliseconds: 300));
    }
    // רובוט אמיתי
    if (_m5 && app.m5.isConnected) {
      final gap = Duration(milliseconds: app.m5.fastMode ? 120 : 450);
      if (now.difference(_followSent) < gap) return;
      _followSent = now;
      _followStopped = false;
      if (l.abs() < 0.05 && r.abs() < 0.05) {
        app.m5.fastStop().catchError((_) {});
      } else {
        app.m5.fastTank(l, r).catchError((Object e) {
          if (mounted && e is PendingHardwareVerification) setState(() => _m5Note = 'הבקר מחובר, אבל "הרובוט האמיתי זז" כבוי.');
        });
      }
    } else {
      _followStopped = false;
    }
  }

  Widget _followPanel() {
    final colors = [...followColors.entries.map((e) => (e.key, e.value.$1, e.value.$3)), if (app.followCustomHue != null) ('custom', 'שלי', _hueArgb(app.followCustomHue!))];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: Text('🎯 מעקב אחרי כדור או קובייה', style: TextStyle(fontWeight: FontWeight.w800))),
            Switch(value: _follow, onChanged: _setFollow),
          ]),
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final c in colors)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    avatar: CircleAvatar(backgroundColor: Color(c.$3), radius: 9),
                    label: Text(c.$2),
                    selected: _followColor == c.$1,
                    onSelected: (_) async {
                      setState(() => _followColor = c.$1);
                      await app.setFollow(color: c.$1);
                      _applyFollowColor();
                    },
                  ),
                ),
              ActionChip(
                avatar: const Icon(Icons.colorize, size: 18),
                label: const Text('תפוס צבע'),
                onPressed: () async {
                  final h = tracker.centerHue;
                  if (h == null) {
                    _toast2('שימו את הכדור במרכז המצלמה');
                    return;
                  }
                  await app.setFollow(color: 'custom', hue: h);
                  setState(() => _followColor = 'custom');
                  _applyFollowColor();
                  _toast2('🎯 נתפס הצבע!');
                },
              ),
            ]),
          ),
          Row(children: [
            Text('לעצור:', style: TextStyle(color: RK.muted, fontSize: 13)),
            Expanded(
              child: Slider(
                min: 0.03,
                max: 0.25,
                value: app.followDistance.clamp(0.03, 0.25).toDouble(),
                label: app.followDistance < 0.06 ? 'רחוק' : (app.followDistance < 0.14 ? 'בינוני' : 'קרוב'),
                divisions: 11,
                onChanged: (v) async {
                  await app.setFollow(dist: v);
                  setState(() {});
                },
              ),
            ),
            Text(app.followDistance < 0.06 ? 'רחוק' : (app.followDistance < 0.14 ? 'בינוני' : 'קרוב'), style: const TextStyle(fontSize: 13)),
          ]),
          Row(children: [
            Expanded(child: Text('מצלמה אחורית (הטלפון על הרובוט)', style: TextStyle(color: RK.muted, fontSize: 13))),
            Switch(
              value: tracker.preferBack,
              onChanged: (v) async {
                tracker.preferBack = v;
                await app.setFollow(back: v);
                setState(() {});
                try {
                  await tracker.restart();
                } catch (_) {}
                if (mounted) setState(() {});
              },
            ),
          ]),
        ]),
      ),
    );
  }

  static int _hueArgb(double h) => HSVColor.fromAHSV(1, h % 360, 0.85, 0.95).toColor().toARGB32();

  // ================= נסיעה בלי הגבלה =================
  RobotCommand? _nonStop; // קדימה/אחורה עד שמגיעה עצירה
  DateTime _nonStopSent = DateTime.fromMillisecondsSinceEpoch(0);

  void _startNonStop(RobotCommand cmd) {
    _nonStop = cmd;
    engine.reset(); // כדי שאגרוף יעצור גם אם הסימן האחרון לפני הנסיעה היה "עצור"
    _nonStopSent = DateTime.fromMillisecondsSinceEpoch(0);
    _toast2(cmd == RobotCommand.forward ? '⏫ קדימה עד שעוצרים' : '⏬ אחורה עד שעוצרים');
  }

  void _cancelNonStop() => _nonStop = null;

  /// בכל פריים: הרובוט ממשיך לנסוע; ברובוט האמיתי — פולס של 2 שניות שמתחדש (נעצר לבד אם החיבור נקטע).
  void _nonStopTick() {
    final c = _nonStop;
    if (c == null || _emergency) return;
    const d = Duration(milliseconds: 300);
    if (_figure) {
      c == RobotCommand.forward ? human.walk(0, max: d) : human.walkBack(max: d);
    } else {
      robot.drive(c == RobotCommand.forward ? 0.8 : -0.8, maxDuration: d);
    }
    if (_m5 && DateTime.now().difference(_nonStopSent) > const Duration(milliseconds: 1500)) {
      _nonStopSent = DateTime.now();
      _sendToM5(c);
    }
  }

  // ================= צבעים נוספים =================
  ExtraColor? _colCand, _colFired;
  int _colCount = 0;

  void _onExtraColor(ExtraColor? c) {
    if (c != _colCand) {
      _colCand = c;
      _colCount = 0;
    }
    if (c == null) {
      _colFired = null;
      return;
    }
    if (++_colCount >= 5 && c != _colFired) {
      _colFired = c;
      if (c == ExtraColor.white || c == ExtraColor.black) _robotColor = Color(extraColorArgb[c]!);
      final acts = app.extraColorActions(c);
      if (acts.isEmpty) return;
      if (acts.length == 1 && acts.first == RobotAction.stop) {
        _stopAll('${extraColorNames[c]}: עצור');
      } else {
        _runActions(acts, extraColorNames[c]!);
      }
    }
  }

  /// עצירה רגילה (לא חירום): מבטלת תוכנית, נסיעה בלי הגבלה ותנועה.
  void _stopAll([String? msg]) {
    _cancelNonStop();
    _programToken++;
    _programRunning = false;
    _blockRunner?.cancel();
    engine.forceStop(DateTime.now());
    robot.stop();
    human.stand();
    if (_m5) _sendToM5(RobotCommand.stop);
    if (msg != null) _toast2(msg);
  }

  // ================= אצבעות =================
  FingerSign? _fCand, _fFired;
  int _fCount = 0;

  void _onFinger(FingerSign? f) {
    if (f != _fCand) {
      _fCand = f;
      _fCount = 0;
    }
    if (f == null) {
      _fFired = null;
      return;
    }
    if (++_fCount >= 5 && f != _fFired) {
      _fFired = f;
      final acts = app.fingerActions(f);
      if (acts.isEmpty) return;
      if (acts.length == 1 && acts.first == RobotAction.stop) {
        _stopAll('${fingerEmoji[f]} עצור');
      } else {
        _runActions(acts, '${fingerEmoji[f]} ${fingerNames[f]}');
      }
    }
  }

  // ================= תנועות גוף נוספות =================
  PoseMove? _moveCand, _moveFired;
  int _moveCount = 0;

  void _onPoseMove(PoseMove? m) {
    if (m != _moveCand) {
      _moveCand = m;
      _moveCount = 0;
    }
    if (m == null) {
      _moveFired = null;
      return;
    }
    if (++_moveCount >= 4 && m != _moveFired) {
      _moveFired = m;
      final acts = app.poseMoveActions(m);
      if (acts.contains(RobotAction.stop) && acts.length == 1) {
        _stopAll('${poseMoveEmoji[m]} עצור');
      } else {
        _runActions(acts, poseMoveNames[m]!);
      }
    }
  }

  // ================= ג'ויסטיק =================

  void _joyMove(Offset v) {
    if (_emergency) return;
    if (v != Offset.zero) _cancelNonStop();
    _joyV = v;
    _programToken++;
    _programRunning = false;
    _blockRunner?.cancel();
    if (!_m5) return;
    // הנעה דיפרנציאלית: קדימה + פנייה. עוצמה בשתי מדרגות (70% / 100% מהסרגל) — מספיק חזק כדי לזוז
    var l = v.dy + v.dx, rr = v.dy - v.dx;
    final big = math.max(l.abs(), rr.abs());
    final level = v.distance < 0.65 ? 0.7 : 1.0;
    if (big > 0) {
      l = l / big * level;
      rr = rr / big * level;
    }
    final q = ((l * 10).round(), (rr * 10).round());
    final now = DateTime.now();
    if (q == (0, 0)) {
      if (_joyLast != null && _joyLast != (0, 0)) app.m5.fastStop().catchError((_) {});
      _joyLast = q;
      return;
    }
    // שלט מהיר: שורה קצרה לבקר — אפשר לשלוח לעיתים קרובות; אחרת (תוכנית לכל פקודה) — בזהירות
    final fast = app.m5.fastMode;
    final changed = _joyLast == null || (q.$1 - _joyLast!.$1).abs() + (q.$2 - _joyLast!.$2).abs() >= (fast ? 2 : 4);
    final minGap = Duration(milliseconds: fast ? 80 : 300), keepAlive = Duration(milliseconds: fast ? 500 : 1400);
    if ((changed && now.difference(_joySent) > minGap) || now.difference(_joySent) > keepAlive) {
      _joySent = now;
      _joyLast = q;
      app.m5.fastTank(q.$1 / 10, q.$2 / 10).catchError((Object e) {
        if (mounted) {
          setState(() => _m5Note = e is PendingHardwareVerification
              ? 'הבקר מחובר, אבל "הרובוט האמיתי זז" כבוי. לוחצים "להפעיל רובוט" למעלה.'
              : 'הרובוט לא הגיב: $e');
        }
      });
    }
  }

  void _joyRelease() {
    if (_latch != null) setState(() => _latch = null);
    _joyV = Offset.zero;
    robot.stop();
    human.stand();
    if (_m5) {
      _joyLast = null;
      app.m5.fastStop().catchError((_) {});
    }
  }

  /// שלט גדול ורספונסיבי: ג'ויסטיק, חיצים גדולים (מחזיקים = נוסע), עצור, צפצוף ונורה.
  Widget _bigRemote({bool compact = false}) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final wide = w > h * 1.1; // טאבלט / מסך רחב
        // גודל כפתור חץ: מתאים לרוחב ולגובה, לפחות 60 (נוח לאצבע של ילד)
        final btn = (wide ? math.min(w * 0.13, h * 0.28) : math.min((w - 40) / 3.2, h * (compact ? 0.30 : 0.17))).clamp(60.0, 140.0).toDouble();
        final joy = (wide ? math.min(w * 0.32, h * 0.8) : math.min(w * 0.6, h * (compact ? 0.9 : 0.38))).clamp(150.0, 320.0).toDouble();
        final dpad = Column(mainAxisSize: MainAxisSize.min, children: [
          _HoldBtn(Icons.arrow_upward, size: btn, latched: _latch == const Offset(0, 1), onDown: () => _latchGo(const Offset(0, 1)), onUp: () {}),
          SizedBox(height: btn * 0.08),
          Row(mainAxisSize: MainAxisSize.min, children: [
            _HoldBtn(Icons.turn_left, size: btn, onDown: () => _press(const Offset(-1, 0)), onUp: _turnUp),
            SizedBox(width: btn * 0.08),
            SizedBox(
              width: btn,
              height: btn,
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: RK.red, padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(btn * 0.25))),
                onPressed: _remoteStop,
                child: FittedBox(child: Padding(padding: const EdgeInsets.all(6), child: Text(_emergency ? 'שחרור' : 'עצור', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)))),
              ),
            ),
            SizedBox(width: btn * 0.08),
            _HoldBtn(Icons.turn_right, size: btn, onDown: () => _press(const Offset(1, 0)), onUp: _turnUp),
          ]),
          SizedBox(height: btn * 0.08),
          _HoldBtn(Icons.arrow_downward, size: btn, latched: _latch == const Offset(0, -1), onDown: () => _latchGo(const Offset(0, -1)), onUp: () {}),
        ]);
        final extras = Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: btn * 1.5, height: btn * 0.75, child: _JoyBtn('🔔', 'צפצוף', onTap: _beep)),
          SizedBox(width: btn * 0.15),
          SizedBox(width: btn * 1.5, height: btn * 0.75, child: _JoyBtn('💡', 'נורה', onTap: _toggleLed)),
        ]);
        final status = Text(
            app.m5.isConnected
                ? (app.m5.fastMode ? '⚡ שלט מהיר פעיל' : (app.m5.driverUnsupported ? 'שלט רגיל' : 'מכינים שלט מהיר…'))
                : 'רובוט במסך · מחזיקים חץ או מזיזים את העיגול',
            style: TextStyle(fontSize: 13, color: RK.muted));
        final joystick = Joystick(size: joy, onChanged: _joyMove, onReleased: _joyRelease);
        if (compact) {
          // מתחת לרובוט במסך: ג'ויסטיק + חיצים בשורה אחת
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: FittedBox(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Joystick(size: math.min(joy, h - 16), onChanged: _joyMove, onReleased: _joyRelease),
                const SizedBox(width: 16),
                Column(mainAxisSize: MainAxisSize.min, children: [dpad, const SizedBox(height: 8), extras]),
              ]),
            ),
          );
        }
        return Container(
          margin: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(24)),
          child: FittedBox(
            child: wide
                ? Row(mainAxisSize: MainAxisSize.min, children: [
                    joystick,
                    const SizedBox(width: 28),
                    Column(mainAxisSize: MainAxisSize.min, children: [dpad, const SizedBox(height: 12), extras, const SizedBox(height: 6), status]),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    status,
                    const SizedBox(height: 6),
                    joystick,
                    const SizedBox(height: 14),
                    dpad,
                    const SizedBox(height: 12),
                    extras,
                  ]),
          ),
        );
      });

  // ---- כפתורי השלט ----
  int _ledIdx = 0;
  static const _ledCycle = [1, 2, 3, 4, 6, 5, 7, 0];

  static const _modeOrder = [
    CameraMode.hand, CameraMode.face, CameraMode.faceId, CameraMode.expressions, CameraMode.pose,
    CameraMode.jump, CameraMode.color, CameraMode.cards, CameraMode.ball,
  ];

  // ---------------- "מי זה?" — זיהוי אנשים לפי יחסי הפנים ----------------
  late List<FaceProfile> _faces = decodeFaces(app.pins.prefs.getString('face_profiles_v1'));
  String? _enrollName;
  final List<List<double>> _enrollSamples = [];
  static const _enrollNeeded = 25;

  Future<void> _saveFaces() async {
    tracker.faceProfiles = _faces;
    await app.pins.prefs.setString('face_profiles_v1', encodeFaces(_faces));
    if (mounted) setState(() {});
  }

  void _addEnrollSample(List<double> v) {
    _enrollSamples.add(v);
    if (_enrollSamples.length < _enrollNeeded) return;
    final name = _enrollName!;
    _enrollName = null;
    final avg = averageVector(_enrollSamples);
    _enrollSamples.clear();
    final existing = _faces.where((f) => f.name == name).firstOrNull;
    if (existing != null) {
      existing.vec = avg; // לומדים מחדש את אותו אדם
    } else {
      _faces.add(FaceProfile(DateTime.now().microsecondsSinceEpoch.toString(), name, avg));
    }
    _saveFaces();
    _toast2('למדתי את $name! 😊');
  }

  Future<void> _enrollNew() async {
    final ctl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('ללמד את הרובוט פנים חדשות'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('כותבים שם, ואז מסתכלים ישר למצלמה כ-3 שניות (קרוב, באור טוב).'),
          const SizedBox(height: 8),
          TextField(controller: ctl, autofocus: true, decoration: const InputDecoration(labelText: 'שם')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('ביטול')),
          FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('להתחיל')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    setState(() {
      _enrollSamples.clear();
      _enrollName = name;
      _camOpen = true;
    });
  }

  void _faceMenu(FaceProfile f) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(f.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: const Text('מה הרובוט יעשה כשהוא מזהה אותו/ה'),
            subtitle: Text(cardSummary(f.card)),
            onTap: () async {
              Navigator.pop(c);
              await editCard(context, f.card);
              if (mounted) setState(() {});
            },
          ),
          ListTile(
            leading: const Icon(Icons.face_retouching_natural),
            title: const Text('ללמוד מחדש את הפנים'),
            onTap: () {
              Navigator.pop(c);
              setState(() {
                _enrollSamples.clear();
                _enrollName = f.name;
              });
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_outline, color: RK.red),
            title: const Text('למחוק'),
            onTap: () {
              Navigator.pop(c);
              _faces.removeWhere((x) => x.id == f.id);
              app.setCardActions(f.card.code, null);
              app.setCardProgram(f.card.code, null);
              _saveFaces();
            },
          ),
        ]),
      ),
    );
  }

  Widget _facePanel() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
        child: _enrollName != null
            ? Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: RK.blue.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Text('📸', style: TextStyle(fontSize: 22)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('לומדים את $_enrollName — מסתכלים ישר למצלמה', style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: _enrollSamples.length / _enrollNeeded),
                    ]),
                  ),
                  TextButton(onPressed: () => setState(() => _enrollName = null), child: const Text('ביטול')),
                ]),
              )
            : SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  FilledButton.tonalIcon(onPressed: _enrollNew, icon: const Icon(Icons.person_add_alt_1), label: const Text('+ פנים')),
                  for (final f in _faces)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(start: 8),
                      child: ActionChip(
                        avatar: Text(tracker.lastFaceName == f.name ? '✅' : '🙂'),
                        label: Text(f.name),
                        onPressed: () => _faceMenu(f),
                      ),
                    ),
                ]),
              ),
      );

  /// אייפון: כמה רבעי סיבוב לתצוגת המצלמה (נשמר לכל מצלמה — קדמית/אחורית).
  String get _iosTurnsKey => 'ios_cam_turns_v2_${tracker.frontCamera ? 'front' : 'back'}';
  // לפי בדיקה באייפון: התמונה מגיעה מסובבת — רבע סיבוב עם כיוון השעון מיישר אותה
  int get _iosTurns => app.pins.prefs.getInt(_iosTurnsKey) ?? 1;
  void _rotateIosPreview() {
    app.pins.prefs.setInt(_iosTurnsKey, (_iosTurns + 1) % 4);
    setState(() {});
  }

  /// חץ למעלה/למטה: נוסע ברציפות עד שלוחצים "עצור" (לא צריך להחזיק).
  Offset? _latch;
  void _latchGo(Offset dir) {
    if (_emergency) setState(() => _emergency = false);
    setState(() => _latch = dir);
    _press(dir);
  }

  /// שחרור כפתור פנייה: אם נסענו ברציפות — ממשיכים באותו כיוון, אחרת עוצרים.
  void _turnUp() => _latch != null ? _press(_latch!) : _joyRelease();

  /// "עצור" בשלט: עוצר תמיד. אם הרובוט כבר עומד — מצב חירום (כמו קודם).
  void _remoteStop() {
    final moving = _latch != null || _joyV != Offset.zero;
    setState(() => _latch = null);
    if (moving && !_emergency) {
      _joyRelease();
      _toast2('✋');
    } else {
      _emergencyStop();
    }
  }

  void _press(Offset dir) {
    _joySent = DateTime.fromMillisecondsSinceEpoch(0); // לשלוח מיד
    _joyLast = null;
    _joyMove(dir);
  }

  void _beep() {
    _toast2('🔔');
    if (_m5) app.m5.fastBeep().catchError((_) {});
  }

  void _toggleLed() {
    final code = _ledCycle[_ledIdx++ % _ledCycle.length];
    final c = M5Repl.ledPalette.where((x) => x.code == code).firstOrNull;
    _setRobotColor(code == 0 ? const Color(0xFF3A3F4B) : Color(c?.argb ?? 0xFFFFFFFF));
    _toast2('💡 ${c?.name ?? ''}');
    if (_m5) app.m5.fastLed(code).catchError((_) {});
  }

  /// בשלט עם רובוט אמיתי: מפעילים מראש את השלט המהיר. במשחק מצלמה: טוענים מראש את הפנייה המדויקת.
  void _warmDriver() {
    if (!_joy && app.m5.isConnected && app.m5.motionEnabled) app.m5.prepareTurns().catchError((_) {});
    if (_joy && app.m5.isConnected && app.m5.motionEnabled) {
      app.m5.ensureDriver().then((_) {
        if (mounted) setState(() {});
      }).catchError((_) {});
    }
  }

  /// בכל פריים: הרובוט הווירטואלי זז לפי הג'ויסטיק; ברובוט האמיתי — שומרים על תנועה כשמחזיקים.
  void _joyTick() {
    if (!_joy || _joyV == Offset.zero || _emergency) return;
    if (app.m5.isConnected) {
      if (_m5 && DateTime.now().difference(_joySent) > Duration(milliseconds: app.m5.fastMode ? 500 : 1400)) _joyMove(_joyV);
      return; // בלי סימולציה כשהרובוט האמיתי מחובר
    }
    final v = _joyV;
    const d = Duration(milliseconds: 250);
    if (_figure) {
      if (v.dy < -0.35 && v.dy.abs() > v.dx.abs()) {
        human.walkBack(max: d);
      } else {
        human.walk(v.dx.abs() < 0.35 ? 0 : (v.dx > 0 ? 1 : -1), max: d);
      }
    } else if (v.dy.abs() >= v.dx.abs()) {
      robot.drive(v.dy, maxDuration: d);
    } else {
      robot.turn(v.dx, maxDuration: d);
    }
    if (_m5 && DateTime.now().difference(_joySent) > const Duration(milliseconds: 1400)) _joyMove(v);
  }

  // ================= פקודות קוליות =================

  Future<void> _toggleVoice() async {
    if (_voiceOn) {
      await _voice.stop();
      setState(() {
        _voiceOn = false;
        _voiceHeard = '';
      });
      return;
    }
    final s = app.voice;
    _voice
      ..lang = s.lang
      ..continuous = s.continuous
      ..onStatus = (st) {
        if (!mounted) return;
        if (st == 'off') setState(() => _voiceOn = false);
      }
      ..onHeard = (t, fin) => _onVoice(t, fin, s);
    final err = await _voice.start();
    if (!mounted) return;
    if (err != null) {
      _toast2(err);
      return;
    }
    setState(() => _voiceOn = true);
    _toast2('🎤 מקשיב… אמרו "קדימה" או "עצור"');
  }

  void _onVoice(String text, bool fin, VoiceSettings s) {
    if (!mounted) return;
    setState(() => _voiceHeard = text);
    final c = VoiceParser.parse(text, s);
    if (c == null) return;
    // "עצור" — מיד, גם באמצע משפט; שאר הפקודות — רק בסוף המשפט
    if (c.kind != VoiceKind.stop && !fin) return;
    final key = '${c.label}|$text';
    if (key == _lastVoice) return;
    _lastVoice = key;
    Future.delayed(const Duration(seconds: 2), () => _lastVoice = null);
    _toast2('🎤 ${c.label}');
    // הצגת המילה במסך הבקר — רק כשאין תנועה אחריה (תוכנית נוספת מעכבת את התנועה)
    if (s.speakBack && _m5 && (c.kind == VoiceKind.stop || c.kind == VoiceKind.melody)) {
      app.m5.showText(c.kind == VoiceKind.action ? actionInfo[c.action]!.name : (c.kind == VoiceKind.stop ? 'עצור' : '♪'), seconds: 0.25).catchError((_) {});
    }
    switch (c.kind) {
      case VoiceKind.stop:
        TonePlayer.stop();
        _stopAll();
      case VoiceKind.action:
        if (_emergency) return _toast2('✋ מצב עצירה — לוחצים "שחרור" כדי שהרובוט יזוז');
        _runActions(List.filled(c.times, c.action!), 'קול', preempt: true);
      case VoiceKind.sequence:
        if (_emergency) return _toast2('✋ מצב עצירה — לוחצים "שחרור" כדי שהרובוט יזוז');
        _runActions(c.actions, c.text, preempt: true);
      case VoiceKind.led:
        final col = M5Repl.ledPalette.where((x) => x.code == c.led).firstOrNull;
        setState(() => _robotColor = c.led == 0 ? const Color(0xFF3A3F4B) : Color(col?.argb ?? 0xFFFFFFFF));
        if (_m5) app.m5.setLedCode(c.led).catchError((_) {});
      case VoiceKind.melody:
        final m = Melody.presets.first;
        final t = app.soundTarget;
        if (t != 2) TonePlayer.play(m).catchError((_) {});
        if (_m5 && t != 1) app.m5.playMelody(m.pythonLines()).catchError((_) {});
      case VoiceKind.text:
        _toast2('🔤 ${c.text}');
        if (_m5) app.m5.showText(c.text, seconds: 0.4).catchError((_) {});
    }
  }

  void _emergencyStop() {
    _programToken++; // מבטל תוכנית כרטיס שרצה
    _programRunning = false;
    _blockRunner?.cancel();
    TonePlayer.stop();
    _joyV = Offset.zero;
    _cancelNonStop();
    setState(() => _emergency = !_emergency);
    engine.forceStop(DateTime.now());
    robot.stop();
    human.stand();
    if (_m5) _sendToM5(RobotCommand.stop);
  }

  void _simulate(Gesture g) {
    for (var i = 0; i < engine.stableFrames; i++) {
      _feed(g);
    }
    _gesture = g;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      engine.resume();
    } else {
      engine.forceStop(DateTime.now(), pause: true);
      robot.stop();
    }
  }

  @override
  void dispose() {
    _voice.stop();
    _blockRunner?.cancel();
    if (_m5 && _joyLast != null) app.m5.stop().catchError((_) {});
    engine.forceStop(DateTime.now(), pause: true);
    WidgetsBinding.instance.removeObserver(this);
    _loop?.cancel();
    _handSub?.cancel();
    tracker.dispose();
    app.m5.onLinkLost = null;
    robot.dispose();
    super.dispose();
  }

  String get _gestureText {
    final action = switch (_gesture) {
      Gesture.openHand => 'קדימה',
      Gesture.fist => 'עצור',
      Gesture.handLeft => 'שמאלה',
      Gesture.handRight => 'ימינה',
      Gesture.none => '',
    };
    if (action.isEmpty) return _detail.isEmpty ? cameraModes[_mode]!.hint : '$_detail · ${cameraModes[_mode]!.hint}';
    return '${_detail.isEmpty ? cameraModes[_mode]!.name : _detail} ← $action';
  }

  void _dragCam(DragUpdateDetails d, double side) {
    setState(() => _camPos = _camShown + d.delta);
  }

  Widget _camButton(IconData icon, String tip, VoidCallback onTap) => Tooltip(
        message: tip,
        child: InkResponse(
          onTap: onTap,
          radius: 22,
          child: Padding(padding: const EdgeInsets.all(6), child: Icon(icon, size: 22, color: Colors.white, semanticLabel: tip)),
        ),
      );

  /// חלון מצלמה ריבועי: גוררים מהפס העליון, מגדילים/מקטינים, ממזערים.
  Widget _cameraWindow(CameraController? cam, double side) {
    return Material(
      elevation: 8,
      color: RK.nightFixed,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: side,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          GestureDetector(
            onPanUpdate: (d) => _dragCam(d, side),
            child: Container(
              height: 40,
              color: RK.navyFixed,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(children: [
                const Icon(Icons.drag_indicator, color: Colors.white54, size: 20),
                const Expanded(child: Text('מצלמה', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600))),
                if (Platform.isIOS) _camButton(Icons.rotate_right, 'לסובב את התמונה', _rotateIosPreview),
                _camButton(Icons.remove, 'להקטין', () => setState(() => _camScale = (_camScale - 0.15).clamp(0.28, 1.0))),
                _camButton(Icons.add, 'להגדיל', () => setState(() => _camScale = (_camScale + 0.15).clamp(0.28, 1.0))),
                _camButton(Icons.close_fullscreen, 'למזער', () => setState(() => _camOpen = false)),
              ]),
            ),
          ),
          SizedBox(
            width: side,
            height: side,
            child: GestureDetector(
              onDoubleTap: () => setState(() => _camScale = _camScale < 0.7 ? 1.0 : 0.45),
              child: Stack(fit: StackFit.expand, children: [
                if (cam != null && cam.value.isInitialized && Platform.isIOS)
                  // אייפון: התמונה מגיעה לרוחב — מסובבים בעצמנו (כפתור ⟳ מכייל אם צריך)
                  ClipRect(
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: RotatedBox(
                        quarterTurns: _iosTurns,
                        child: SizedBox(
                          width: cam.value.previewSize?.width ?? 640,
                          height: cam.value.previewSize?.height ?? 480,
                          child: cam.buildPreview(),
                        ),
                      ),
                    ),
                  )
                else if (cam != null && cam.value.isInitialized)
                  // אנדרואיד: התצוגה עוקבת אחרי כיוון המסך — לרוחב התמונה רחבה, לאורך היא גבוהה
                  ValueListenableBuilder<CameraValue>(
                    valueListenable: cam,
                    builder: (context, v, _) {
                      final land = v.deviceOrientation == DeviceOrientation.landscapeLeft ||
                          v.deviceOrientation == DeviceOrientation.landscapeRight;
                      final long = v.previewSize?.longestSide ?? 640, short = v.previewSize?.shortestSide ?? 480;
                      return ClipRect(
                        child: FittedBox(
                          fit: BoxFit.cover,
                          child: SizedBox(
                            width: land ? long : short,
                            height: land ? short : long,
                            child: CameraPreview(cam),
                          ),
                        ),
                      );
                    },
                  )
                else
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(_cameraError ?? 'פותחים מצלמה…',
                          textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Colors.white)),
                    ),
                  ),
                CustomPaint(
                    painter: _HandPainter(_hand,
                        mirrored: tracker.frontCamera,
                        face: _faceBox,
                        pose: _pose,
                        ball: _mode == CameraMode.ball ? _ball : null,
                        color: _mode == CameraMode.color ? _seenColor : null,
                        colorName: _detail,
                        phase: DateTime.now().millisecondsSinceEpoch / 1000)),
                // ידית שינוי גודל: גוררים את הפינה
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    onPanUpdate: (d) => setState(() {
                      final delta = (d.delta.dx + d.delta.dy) / 2;
                      _camScale = (_camScale + delta / _screenW).clamp(0.28, 1.0);
                    }),
                    child: Semantics(
                      label: 'שינוי גודל המצלמה',
                      child: Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.bottomRight,
                        padding: const EdgeInsets.all(4),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.open_in_full, size: 16, color: Colors.white),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  /// מצלמה ממוזערת: כפתור קטן שאפשר לגרור ולפתוח שוב.
  Widget _cameraPill() => GestureDetector(
        onPanUpdate: (d) => setState(() => _camPos = _camShown + d.delta),
        child: Material(
          elevation: 6,
          color: RK.nightFixed,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () {
              if (!_camStarted) _startCamera();
              setState(() => _camOpen = true);
            },
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.videocam, color: Colors.white, size: 20),
                SizedBox(width: 6),
                Text('מצלמה', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cam = tracker.controller;
    return Scaffold(
      appBar: AppBar(
        title: Text(_joy && !_camOpen ? 'שלט ג\'ויסטיק' : 'מצב ${cameraModes[_mode]!.name}'),
        actions: [
          if (app.m5.isConnected) const BatteryBadge(),
          IconButton(
            tooltip: _voiceOn ? 'הפסקת פקודות קוליות' : 'פקודות קוליות',
            onPressed: _toggleVoice,
            onLongPress: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceScreen())),
            icon: Icon(_voiceOn ? Icons.mic : Icons.mic_none, color: _voiceOn ? RK.red : null),
          ),
          IconButton(
            tooltip: _joy ? 'כפתורים' : 'ג\'ויסטיק',
            onPressed: () {
              _joyRelease();
              setState(() => _joy = !_joy);
              _warmDriver();
            },
            icon: Icon(_joy ? Icons.keyboard : Icons.sports_esports, color: _joy ? RK.orange : null),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Center(
                child: Text(_figure ? '⭐ $_figScore' : '⭐ ${game.score}  · שלב ${game.level}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, screen) {
          final side = (screen.maxWidth * _camScale).clamp(110.0, math.min(screen.maxWidth, screen.maxHeight - 40) - 4).toDouble();
          final pos = _camPos ?? Offset(screen.maxWidth - side - 16, 120);
          final clamped = Offset(
            pos.dx.clamp(0.0, math.max(0.0, screen.maxWidth - (_camOpen ? side : 120))).toDouble(),
            pos.dy.clamp(0.0, math.max(0.0, screen.maxHeight - (_camOpen ? side + 40 : 44))).toDouble(),
          );
          _camShown = clamped;
          _screenW = screen.maxWidth;
          return Stack(children: [
            Positioned.fill(child: Column(children: [
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                for (final m in _modeOrder)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: ChoiceChip(
                      label: Text(cameraModes[m]!.name),
                      selected: m == _mode,
                      onSelected: (_) => _setMode(m),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: true, label: Text('דמות'), icon: Icon(Icons.accessibility_new)),
                    ButtonSegment(value: false, label: Text('רכב'), icon: Icon(Icons.smart_toy_outlined)),
                  ],
                  selected: {_figure},
                  onSelectionChanged: (v) {
                    engine.forceStop(DateTime.now());
                    robot.stop();
                    human.stand();
                    setState(() => _figure = v.first);
                    app.setHumanoid(v.first);
                  },
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _openRules,
                icon: const Icon(Icons.tune),
                label: Text(_rules.level == 1 ? 'הכללים שלי' : 'כללים · רמה 2'),
              ),
            ]),
          ),
          if (_mode == CameraMode.faceId) _facePanel(),
          if (_mode == CameraMode.ball) _followPanel(),
          if (_mode == CameraMode.cards)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CardsScreen())),
                icon: const Icon(Icons.style),
                label: const Text('אילו כרטיסים הרובוט מכיר? · הדפסה'),
              ),
            ),
          if (_m5)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
              child: Row(children: [
                const Expanded(child: M5SpeedSlider(compact: true)),
                if (!app.m5.motionEnabled)
                  TextButton(
                    onPressed: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => const ConnectScreen()));
                      if (mounted) setState(() => _m5Note = null);
                    },
                    child: const Text('להפעיל רובוט'),
                  ),
              ]),
            ),
          if (_m5Note != null) _Banner(_m5Note!),
          if (_voiceOn)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Row(children: [
                Icon(Icons.graphic_eq, color: RK.red),
                const SizedBox(width: 6),
                Expanded(child: Text(_voiceHeard.isEmpty ? 'מקשיב… (לחיצה ארוכה על 🎤 = הסבר והגדרות)' : 'שמעתי: "$_voiceHeard"', maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ),
          // סטטוס: מה המצלמה רואה
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _ConfidenceBar(text: _gestureText, value: engine.confidence),
          ),
          // הזירה ממלאת את המסך; המצלמה בחלון צף שאפשר להזיז ולשנות גודל.
          // בשלט עם רובוט אמיתי — בלי סימולציה (רק הרובוט האמיתי זז)
          if (_joy && app.m5.isConnected)
            Expanded(child: _bigRemote())
          else
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 6),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: RK.cream, borderRadius: BorderRadius.circular(22)),
              child: Stack(children: [
                Positioned.fill(
                    child: CustomPaint(
                        painter: _figure
                            ? HumanoidPainter(human, _figStarX, body: _robotColor, ball: _ball, mirrored: tracker.frontCamera)
                            : _ArenaPainter(robot, game, body: _robotColor, ball: _ball, mirrored: tracker.frontCamera))),
                if (_faceSeen) _exprCard(),
                if (_toast != null)
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(color: RK.nightFixed, borderRadius: BorderRadius.circular(16)),
                      child: Text(_toast!, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ),
              ]),
            ),
          ),
          if (_joy && !app.m5.isConnected)
            SizedBox(height: math.min(260, MediaQuery.sizeOf(context).height * 0.34), child: _bigRemote(compact: true))
          else if (_joy)
            const SizedBox(height: 8)
          else
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Row(children: [
              _SimBtn(Icons.arrow_forward, 'ימינה', () => _simulate(Gesture.handRight)),
              _SimBtn(Icons.arrow_upward, 'קדימה', () => _simulate(Gesture.openHand)),
              _SimBtn(Icons.arrow_back, 'שמאלה', () => _simulate(Gesture.handLeft)),
              _SimBtn(Icons.arrow_downward, 'אחורה', () => _runActions([RobotAction.backward], 'אחורה')),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: RK.red, minimumSize: const Size(0, 64)),
                  onPressed: _emergencyStop,
                  child: Text(_emergency ? 'שחרור' : 'עצור!', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                ),
              ),
            ]),
          ),
            ])),
            // חלון המצלמה צף מעל כל המסך
            Positioned(
              left: clamped.dx,
              top: clamped.dy,
              child: _camOpen ? _cameraWindow(cam, side) : _cameraPill(),
            ),
          ]);
        }),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final String text;
  const _Banner(this.text);
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: RK.warnBg, borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: const TextStyle(fontSize: 14)),
      );
}

class _SimBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _SimBtn(this.icon, this.label, this.onTap);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Tooltip(
            message: label,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: RK.navy2, minimumSize: const Size(0, 64), padding: EdgeInsets.zero),
              onPressed: onTap,
              child: Icon(icon, size: 30, semanticLabel: label),
            ),
          ),
        ),
      );
}

class _ConfidenceBar extends StatelessWidget {
  final String text;
  final double value;
  const _ConfidenceBar({required this.text, required this.value});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: RK.night.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(text, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(value: value, minHeight: 8, color: RK.green, backgroundColor: RK.textA(0.12)),
          ),
        ]),
      );
}

class _HandPainter extends CustomPainter {
  final List<Pt>? hand;
  final bool mirrored;
  final Rect? face;
  final Map<String, Pt>? pose;
  final BallInfo? ball;
  final int? color;
  final String colorName;
  final double phase; // שניות — להנפשה
  _HandPainter(this.hand, {required this.mirrored, this.face, this.pose, this.ball, this.color, this.colorName = '', this.phase = 0});

  /// הנפשה: טבעות מתרחבות בצבע שזוהה / סביב הכדור, ונצנוצים.
  void _paintColorFx(Canvas canvas, Size size) {
    final col = color;
    if (col == null) return;
    final c = Color(col);
    final center = size.center(Offset.zero);
    final base = size.shortestSide * 0.18;
    for (var i = 0; i < 3; i++) {
      final t = ((phase * 0.9) + i / 3) % 1.0;
      canvas.drawCircle(center, base + t * size.shortestSide * 0.32,
          Paint()..color = c.withValues(alpha: (1 - t) * 0.85)..style = PaintingStyle.stroke..strokeWidth = 6 * (1 - t) + 2);
    }
    canvas.drawCircle(center, base * 0.55, Paint()..color = c);
    canvas.drawCircle(center, base * 0.55, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 4);
    for (var k = 0; k < 8; k++) {
      final a = k * math.pi / 4 + phase * 1.5;
      final rr = base * (1.25 + 0.15 * math.sin(phase * 6 + k));
      canvas.drawCircle(center + Offset(math.cos(a), math.sin(a)) * rr, 4, Paint()..color = Colors.white.withValues(alpha: 0.9));
    }
    if (colorName.isNotEmpty) {
      final tp = TextPainter(
          text: TextSpan(text: colorName, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, shadows: [Shadow(blurRadius: 6)])),
          textDirection: TextDirection.rtl)
        ..layout();
      tp.paint(canvas, Offset(center.dx - tp.width / 2, size.height - tp.height - 12));
    }
  }

  void _paintBallFx(Canvas canvas, Size size) {
    final b = ball;
    if (b == null) return;
    final x = (mirrored ? 1 - b.cx : b.cx) * size.width;
    final p = Offset(x, b.cy.clamp(0.0, 1.0) * size.height);
    final r = (math.sqrt(b.area.clamp(0.0005, 0.5)) * size.shortestSide * 0.7).clamp(16.0, size.shortestSide * 0.45).toDouble();
    final c = Color(b.argb);
    final pulse = 1 + 0.12 * math.sin(phase * 8);
    canvas.drawCircle(p, r * pulse, Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 5);
    canvas.drawCircle(p, r * pulse + 8, Paint()..color = Colors.white.withValues(alpha: 0.8)..style = PaintingStyle.stroke..strokeWidth = 2);
    // כוונת מסתובבת
    for (var k = 0; k < 4; k++) {
      final a = k * math.pi / 2 + phase * 2;
      final o = p + Offset(math.cos(a), math.sin(a)) * (r * pulse + 18);
      canvas.drawLine(o, p + Offset(math.cos(a), math.sin(a)) * (r * pulse + 30), Paint()..color = c..strokeWidth = 5..strokeCap = StrokeCap.round);
    }
    final t = (phase * 1.2) % 1.0;
    canvas.drawCircle(p, r + t * r * 1.4, Paint()..color = c.withValues(alpha: (1 - t) * 0.7)..style = PaintingStyle.stroke..strokeWidth = 3);
    final tp = TextPainter(
        text: const TextSpan(text: '⚽ כדור!', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900, shadows: [Shadow(blurRadius: 6)])),
        textDirection: TextDirection.rtl)
      ..layout();
    tp.paint(canvas, Offset((p.dx - tp.width / 2).clamp(4.0, size.width - tp.width - 4).toDouble(), (p.dy - r - 52).clamp(4.0, size.height).toDouble()));
  }
  static const _poseBones = [
    ['ls', 'rs'], ['ls', 'le'], ['le', 'lw'], ['rs', 're'], ['re', 'rw'], ['ls', 'lh'], ['rs', 'rh'], ['lh', 'rh'],
    ['lh', 'lk'], ['lk', 'la'], ['rh', 'rk'], ['rk', 'ra'],
  ];
  static const _bones = [
    [0, 1], [1, 2], [2, 3], [3, 4], [0, 5], [5, 6], [6, 7], [7, 8], [5, 9], [9, 10], [10, 11], [11, 12],
    [9, 13], [13, 14], [14, 15], [15, 16], [13, 17], [0, 17], [17, 18], [18, 19], [19, 20],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    _paintColorFx(canvas, size);
    _paintBallFx(canvas, size);
    final fb = face;
    if (fb != null) {
      final r = Rect.fromLTRB(fb.left * size.width, fb.top * size.height, fb.right * size.width, fb.bottom * size.height);
      canvas.drawRRect(
          RRect.fromRectAndRadius(r, const Radius.circular(14)),
          Paint()
            ..color = RK.green
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    }
    final ps = pose;
    if (ps != null && ps.isNotEmpty) {
      Offset q(Pt p) => Offset(p.x * size.width, p.y * size.height);
      final bone = Paint()
        ..color = RK.orange
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round;
      for (final b in _poseBones) {
        final a = ps[b[0]], c = ps[b[1]];
        if (a != null && c != null) canvas.drawLine(q(a), q(c), bone);
      }
      final joint = Paint()..color = RK.sky;
      for (final p in ps.values) {
        canvas.drawCircle(q(p), 6, joint);
      }
      final nose = ps['nose'];
      if (nose != null) canvas.drawCircle(q(nose), 14, Paint()..color = RK.green..style = PaintingStyle.stroke..strokeWidth = 3);
    }
    final h = hand;
    if (h == null || h.length < 21) return;
    Offset o(Pt p) => Offset((mirrored ? 1 - p.x : p.x) * size.width, p.y * size.height);
    final line = Paint()
      ..color = RK.orange
      ..strokeWidth = 3;
    for (final b in _bones) {
      canvas.drawLine(o(h[b[0]]), o(h[b[1]]), line);
    }
    final dot = Paint()..color = RK.sky;
    for (final p in h) {
      canvas.drawCircle(o(p), 4, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _HandPainter old) => true;
}

class _ArenaPainter extends CustomPainter {
  final VirtualRobot robot;
  final HandMagicGame game;
  final Color body;
  final BallInfo? ball;
  final bool mirrored;
  _ArenaPainter(this.robot, this.game, {this.body = RK.blue, this.ball, this.mirrored = true});

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = const Color(0xFFE3D6C3);
    for (var x = 12.0; x < size.width; x += 22) {
      for (var y = 12.0; y < size.height; y += 22) {
        canvas.drawCircle(Offset(x, y), 1.5, grid);
      }
    }
    // כוכב
    final s = Offset(game.star.x * size.width, game.star.y * size.height);
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? 16.0 : 7.0;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = s + Offset(math.cos(a) * r, math.sin(a) * r);
      if (i == 0) {
        star.moveTo(p.dx, p.dy);
      } else {
        star.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(star..close(), Paint()..color = const Color(0xFFF08A00));

    // רובוט
    canvas.save();
    canvas.translate(robot.x * size.width, robot.y * size.height);
    canvas.rotate(robot.heading);
    final shell = RRect.fromRectAndRadius(const Rect.fromLTWH(-22, -20, 44, 40), const Radius.circular(12));
    final wheel = Paint()..color = RK.navyFixed;
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-28, -12, 8, 24), const Radius.circular(3)), wheel);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(20, -12, 8, 24), const Radius.circular(3)), wheel);
    canvas.drawRRect(shell, Paint()..color = body);
    final eye = Paint()..color = Color(robot.lightColor);
    canvas.drawCircle(const Offset(-8, -8), 4, eye);
    canvas.drawCircle(const Offset(8, -8), 4, eye);
    canvas.drawPath(
        Path()
          ..moveTo(-6, -26)
          ..lineTo(6, -26)
          ..lineTo(0, -34)
          ..close(),
        Paint()..color = RK.orange);
    canvas.restore();

    // הכדור שהמצלמה רואה — באותו צבע, לפני הרובוט
    final bl = ball;
    if (bl != null) {
      final cx = mirrored ? 1 - bl.cx : bl.cx;
      final lateral = (cx - 0.5) * 0.5;
      final ahead = 0.07 + (1 - (bl.area * 5).clamp(0.0, 1.0)) * 0.25;
      final hd = robot.heading;
      final bx = robot.x + math.sin(hd) * ahead + math.cos(hd) * lateral;
      final by = robot.y - math.cos(hd) * ahead + math.sin(hd) * lateral;
      final c = Offset(bx * size.width, by * size.height);
      final rad = 10 + (bl.area * 60).clamp(0.0, 14.0);
      canvas.drawCircle(c + const Offset(2, 3), rad, Paint()..color = const Color(0x33000000));
      canvas.drawCircle(c, rad, Paint()..color = Color(bl.argb));
      canvas.drawCircle(c - Offset(rad * 0.35, rad * 0.35), rad * 0.3, Paint()..color = const Color(0x66FFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant _ArenaPainter old) => true;
}


/// סביבת הרצה של תוכנית בלוקים בתוך מסך המשחק (בטלפון).
class _GameHost extends BlockHost {
  final _HandMagicScreenState st;
  final bool phoneSound;
  _GameHost(this.st, {required this.phoneSound});

  bool get _alive => st.mounted;

  @override
  Future<void> delay(Duration d) => Future<void>.delayed(d);

  @override
  Future<void> led(int code) async {
    if (!_alive) return;
    final c = M5Repl.ledPalette.where((x) => x.code == code).firstOrNull;
    st._setRobotColor(code == 0 ? const Color(0xFF3A3F4B) : Color(c?.argb ?? 0xFFFFFFFF));
  }

  void _move(RobotCommand cmd, double speed, Duration d) {
    if (st._figure) {
      switch (cmd) {
        case RobotCommand.forward:
          st.human.walk(0, max: d);
        case RobotCommand.backward:
          st.human.walkBack(max: d);
        case RobotCommand.turnLeft:
          st.human.walk(-1, max: d);
        case RobotCommand.turnRight:
          st.human.walk(1, max: d);
        case RobotCommand.stop:
          st.human.stand();
      }
      return;
    }
    switch (cmd) {
      case RobotCommand.forward:
        st.robot.drive(speed, maxDuration: d);
      case RobotCommand.backward:
        st.robot.drive(-speed, maxDuration: d);
      case RobotCommand.turnLeft:
        st.robot.turn(-speed, maxDuration: d);
      case RobotCommand.turnRight:
        st.robot.turn(speed, maxDuration: d);
      case RobotCommand.stop:
        st.robot.stop();
    }
  }

  @override
  Future<void> action(Block b) async {
    if (!_alive) return;
    switch (b.type) {
      case BlockType.stop:
        _move(RobotCommand.stop, 0, Duration.zero);
      case BlockType.beep:
        if (phoneSound) st._toast2('🔔 ביפ!');
        await delay(const Duration(milliseconds: 300));
      case BlockType.motorOn:
        _move(b.motor, 0.8, const Duration(seconds: 60));
      case BlockType.turnDeg:
        final d = Duration(milliseconds: (b.value.abs() * math.pi / 180 / 2.2 * 1000).round());
        _move(b.motor == RobotCommand.turnLeft ? RobotCommand.turnLeft : RobotCommand.turnRight, 1, d);
        await delay(d);
        _move(RobotCommand.stop, 0, Duration.zero);
      case BlockType.motorDeg:
        st._toast2('⚙️ M${b.times == 2 ? 2 : 1} ${b.value.round()}°');
        await delay(Duration(milliseconds: (b.value.abs() / 360 * 1000).round().clamp(300, 4000)));
      case BlockType.driveCm:
      case BlockType.driveSync:
        final d = Duration(milliseconds: b.type == BlockType.driveCm ? (b.value.abs() * 50).round() : (b.seconds * 1000).round());
        _move(b.motor == RobotCommand.backward ? RobotCommand.backward : RobotCommand.forward, 0.8, d);
        await delay(d);
        _move(RobotCommand.stop, 0, Duration.zero);
      case BlockType.action when nonStopActions.containsKey(b.action):
        _move(nonStopActions[b.action]!, 0.8, const Duration(seconds: 60));
      case BlockType.action:
        if (b.action == RobotAction.beep && phoneSound) st._toast2('🔔 ביפ!');
        if (st._figure) {
          st.human.play(b.action);
          await delay(Duration(milliseconds: actionInfo[b.action]!.ms));
        } else {
          for (final s in actionInfo[b.action]!.carSteps) {
            final d = Duration(milliseconds: s.ms);
            _move(s.cmd, s.speed, d);
            await delay(d);
          }
        }
        _move(RobotCommand.stop, 0, Duration.zero);
      default:
        break;
    }
  }

  @override
  Future<double?> sensor(SensorKind k) async => null; // בטלפון אין חיישנים — התנאי לא מתקיים

  @override
  Future<void> text(String t, bool scrolling, double seconds) async {
    if (_alive) st._toast2('🔤 $t');
    await delay(Duration(milliseconds: (seconds * 1000).round().clamp(600, 3000)));
  }

  @override
  Future<void> drawing(LedDrawing d, double seconds) async {
    if (_alive) st._toast2('🖼 ${d.name}');
    await delay(Duration(milliseconds: (seconds * 1000).round()));
  }

  @override
  Future<void> melody(Melody m) async {
    if (phoneSound) {
      try {
        await TonePlayer.play(m);
      } catch (_) {}
    }
    await delay(Duration(milliseconds: (m.totalSeconds * 1000).round()));
  }
}


/// מסך הלד הקטן של הבקר (7×5) — מציג את הציור של ההבעה.
class _MiniMatrix extends StatelessWidget {
  final LedDrawing d;
  const _MiniMatrix(this.d);
  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: const Color(0xFF0B1530), borderRadius: BorderRadius.circular(8)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var y = 0; y < LedDrawing.height; y++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var x = 0; x < LedDrawing.width; x++)
                  Container(
                    margin: const EdgeInsets.all(1.5),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: d.at(x, y) ? const Color(0xFFFF5A6E) : const Color(0xFF26355E)),
                  ),
              ]),
          ]),
        ),
      );
}


class _JoyBtn extends StatelessWidget {
  final String emoji, label;
  final VoidCallback onTap;
  const _JoyBtn(this.emoji, this.label, {required this.onTap});
  @override
  Widget build(BuildContext context) => FilledButton.tonal(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 46), padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
        onPressed: onTap,
        child: FittedBox(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('$emoji $label', style: const TextStyle(fontSize: 20)))),
      );
}

/// כפתור "מחזיקים = נוסע, עוזבים = עוצר".
class _HoldBtn extends StatefulWidget {
  final IconData icon;
  final VoidCallback onDown, onUp;
  final double size;
  final bool latched; // נוסע ברציפות — הכפתור נשאר מודגש
  const _HoldBtn(this.icon, {required this.onDown, required this.onUp, this.size = 64, this.latched = false});
  @override
  State<_HoldBtn> createState() => _HoldBtnState();
}

class _HoldBtnState extends State<_HoldBtn> {
  bool _down = false;
  void _set(bool d) => setState(() => _down = d);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTapDown: (_) {
          _set(true);
          widget.onDown();
        },
        onTapUp: (_) {
          _set(false);
          widget.onUp();
        },
        onTapCancel: () {
          _set(false);
          widget.onUp();
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            color: _down || widget.latched ? RK.orange : RK.blue,
            borderRadius: BorderRadius.circular(widget.size * 0.25),
            boxShadow: _down ? null : const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3))],
          ),
          child: Icon(widget.icon, color: Colors.white, size: widget.size * 0.55),
        ),
      );
}
