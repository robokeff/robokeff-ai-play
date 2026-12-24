import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:hand_landmarker/hand_landmarker.dart';
import 'package:vision_hand/vision_hand.dart';

import '../gesture_rules/gesture.dart';
import 'camera_rules.dart';
import 'face_id.dart';
import 'cards.dart';

/// תוצאה מכל מסגרת: הכוונה + מידע לציור על המסך.
class VisionResult {
  final Gesture gesture;
  final List<Pt>? hand; // 21 נקודות (0..1)
  final String detail; // טקסט קצר לילד
  final bool jumped;
  final RobotCard? card; // כרטיס תוכנית שזוהה עכשיו (פעם אחת)
  final double? armL, armR; // זוויות ידיים של הילד (0 = למטה, π = למעלה)
  final double? headTilt; // הטיית ראש ברדיאנים
  final BallInfo? ball; // כדור שזוהה (מיקום, גודל וצבע)
  final int? shownColor; // הצבע שמראים למצלמה (ARGB) — הרובוט נצבע בו
  final Rect? faceBox; // מסגרת הפנים (0..1, כמו שרואים על המסך)
  /// "מי זה?": וקטור יחסי הפנים (להרשמה), ושם מי שזוהה.
  final List<double>? faceVec;
  final String? faceName;
  final Map<String, Pt>? pose; // נקודות הגוף (0..1, כמו שרואים על המסך)
  final PoseMove? poseMove; // ידיים פתוחות / שלובות / הרמת רגל
  final ExtraColor? extraColor; // כתום, סגול, ורוד, תכלת, לבן, שחור
  final FingerSign? finger; // אגודל / מורה / זרת / ✌ / שלוש
  const VisionResult(this.gesture,
      {this.hand,
      this.detail = '',
      this.jumped = false,
      this.card,
      this.armL,
      this.armR,
      this.headTilt,
      this.ball,
      this.shownColor,
      this.faceBox,
      this.faceVec,
      this.faceName,
      this.pose,
      this.poseMove,
      this.extraColor,
      this.finger});
}

/// מצלמה אחת לכל המצבים. הכול על המכשיר — אין שמירה ואין שליחה של תמונות.
class VisionHub {
  CameraController? controller;
  CameraMode mode = CameraMode.hand;
  bool frontCamera = true;
  final _out = StreamController<VisionResult>.broadcast();
  Stream<VisionResult> get results => _out.stream;

  /// לבדיקות: מסגרת זיהוי מדומה.
  @visibleForTesting
  void addForTest(VisionResult r) => _out.add(r);
  bool get ready => controller?.value.isInitialized ?? false;

  HandLandmarkerPlugin? _hand;
  StreamSubscription<List<Hand>>? _handSub;
  FaceDetector? _face;
  PoseDetector? _pose;
  BarcodeScanner? _cards;
  final jump = JumpDetector();
  bool _busy = false;
  String? _lastCard;
  DateTime _lastCardAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  /// מעקב צבע: הגוון שמחפשים (null = הצבע הבולט ביותר).
  double? targetHue;
  /// הגוון שבמרכז התמונה עכשיו — ל"תפוס צבע".
  double? centerHue;
  /// מצלמה אחורית (כשהטלפון מונח על הרובוט ומסתכל קדימה).
  bool preferBack = false;

  /// סיבוב המסך ביחס לכיוון הטבעי של המכשיר (אנדרואיד), במעלות.
  static const _display = MethodChannel('robokeff/display');
  int _displayDeg = 0;
  DeviceOrientation? _uiOrient;
  DateTime _rotAt = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _refreshDisplayRotation() async {
    if (!Platform.isAndroid) return;
    _rotAt = DateTime.now();
    try {
      final r = await _display.invokeMethod<int>('rotation');
      if (r != null) _displayDeg = (r % 4) * 90;
    } catch (_) {}
  }

  /// המסך הסתובב (לאורך↔לרוחב, או היפוך 180°) → מעדכנים את סיבוב התמונה.
  void _onCamValue(CameraController c) {
    final o = c.value.deviceOrientation;
    if (o == _uiOrient) return;
    _uiOrient = o;
    _refreshDisplayRotation();
  }

  /// בכמה לסובב את תמונת המצלמה כדי שתהיה זקופה על המסך כפי שהוא עכשיו.
  int frameRotation(CameraController c) {
    final s = c.description.sensorOrientation;
    if (!Platform.isAndroid) return s;
    return frameRotationFor(s, _displayDeg, front: c.description.lensDirection == CameraLensDirection.front);
  }

  Future<void> restart() async {
    await stop();
    await start();
  }

  Future<void> start() async {
    final cams = await availableCameras();
    if (cams.isEmpty) throw Exception('לא נמצאה מצלמה');
    final want = preferBack ? CameraLensDirection.back : CameraLensDirection.front;
    final cam = cams.firstWhere((c) => c.lensDirection == want, orElse: () => cams.first);
    frontCamera = cam.lensDirection == CameraLensDirection.front;
    // אייפון: BGRA ורזולוציה בינונית (זיהוי היד של אפל וההמרה לצבעים מהירים יותר)
    final c = CameraController(cam, Platform.isIOS ? ResolutionPreset.medium : ResolutionPreset.high,
        enableAudio: false, imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420);
    await c.initialize();
    // פוקוס וחשיפה אוטומטיים — תמונה חדה לברקודים ולפנים
    if (Platform.isIOS) {
      try {
        // אייפון: האפליקציה לאורך והתצוגה מסובבת ידנית (כפתור ⟳) — נועלים כמו קודם
        await c.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } catch (_) {}
    } else {
      // אנדרואיד: לא נועלים. התצוגה עוקבת אחרי כיוון המסך (לאורך/לרוחב, גם בטאבלט שהטבעי שלו לרוחב),
      // ונקודות היד/פנים/כדור מסובבות לפי סיבוב המסך בפועל (frameRotation).
      _uiOrient = c.value.deviceOrientation;
      await _refreshDisplayRotation();
      c.addListener(() => _onCamValue(c));
    }
    try {
      await c.setFocusMode(FocusMode.auto);
      await c.setExposureMode(ExposureMode.auto);
    } catch (_) {}
    controller = c;

    if (!Platform.isIOS) {
      _hand = HandLandmarkerPlugin.create(numHands: 1, minHandDetectionConfidence: 0.6, delegate: HandLandmarkerDelegate.cpu);
      _handSub = _hand!.landmarkStream.listen((list) {
        if (mode != CameraMode.hand) return;
        _emitHand(list.isEmpty ? null : list.first.landmarks.map((l) => Pt(l.x, l.y)).toList(), c);
      });
    }

    await c.startImageStream(_onFrame);
  }

  /// נקודות היד (בכיוון החיישן) → מסובבים למסך, מזהים אצבע/תנועה ושולחים.
  void _emitHand(List<Pt>? raw, CameraController c, {bool upright = false}) {
    // מסובבים לכיוון המסך — אחרת הציור (וימינה/שמאלה) מסובבים ב-90°
    final lm = raw == null ? null : (upright ? raw : uprightLandmarks(raw, frameRotation(c)));
    final finger = classifyFingers(lm);
    final g = finger != null ? Gesture.none : HandClassifier(mirrored: frontCamera).classify(lm);
    _out.add(VisionResult(g, hand: lm, finger: finger, detail: lm == null ? 'לא רואים יד' : (finger != null ? '${fingerEmoji[finger]} ${fingerNames[finger]}' : '')));
  }

  void setMode(CameraMode m) {
    mode = m;
    _busy = false;
  }

  Future<void> _onFrame(CameraImage image) async {
    final now = DateTime.now();
    if (now.difference(_last).inMilliseconds < 80 || _busy) return;
    _last = now;
    final c = controller;
    if (c == null) return;
    // ביטחון: מרעננים את סיבוב המסך פעם בשנייה (אם אירוע הסיבוב התפספס)
    if (Platform.isAndroid && now.difference(_rotAt).inMilliseconds > 1000) _refreshDisplayRotation();
    try {
      switch (mode) {
        case CameraMode.hand:
          if (Platform.isIOS) {
            _busy = true;
            final p = image.planes.first;
            final pts = await VisionHand.detect(p.bytes, image.width, image.height, p.bytesPerRow, orientation: _iosOrient);
            // Vision כבר מחזיר בכיוון המסך; הציור משקף במצלמה קדמית — לכן שולחים "לא משוקף"
            if (mode == CameraMode.hand) _emitHand(pts?.map((e) => _unmirror(e.$1, e.$2)).toList(), c, upright: true);
          } else {
            _hand?.processFrame(image, frameRotation(c));
          }
        case CameraMode.color:
          final (r, g, b) = centerColor(_yuv(image));
          final col = classifyColor(r, g, b);
          final (_, sat, val) = rgbToHsv(r, g, b);
          final vivid = sat > 0.35 && val > 0.2;
          final extra = col == CardColor.none ? classifyExtraColor(r, g, b) : null;
          _out.add(VisionResult(colorToGesture(col),
              detail: extra != null ? extraColorNames[extra]! : _colorName(col),
              shownColor: vivid ? (0xFF000000 | (r << 16) | (g << 8) | b) : null,
              extraColor: extra));
        case CameraMode.ball:
          final yuv = _yuv(image);
          final (cr, cg, cb) = centerColor(yuv);
          final (ch, cs, cv) = rgbToHsv(cr, cg, cb);
          centerHue = cs > 0.35 && cv > 0.2 ? ch : null;
          final raw = findColorBlob(yuv, hue: targetHue);
          // מסובבים את המרכז לכיוון המסך (התמונה מהחיישן מסובבת ב-90°)
          BallInfo? ball;
          if (raw != null) {
            final up = uprightLandmarks([Pt(raw.cx, raw.cy)], frameRotation(c)).single;
            ball = BallInfo(up.x, raw.area, raw.r, raw.g, raw.b, cy: up.y);
          }
          _out.add(VisionResult(ballToGesture(ball == null ? null : (ball.cx, ball.area), mirrored: frontCamera),
              detail: ball == null ? 'לא רואים את הכדור/הקובייה' : 'רואים! גודל ${(ball.area * 100).round()}%', ball: ball));
        case CameraMode.faceId when Platform.isIOS:
          _busy = true;
          final p = image.planes.first;
          final f = await VisionHand.face(p.bytes, image.width, image.height, p.bytesPerRow, orientation: _iosOrient);
          if (f == null) {
            _emitFaceId(null, null, now, frontal: false);
          } else {
            double n(String k) => (f[k] as num?)?.toDouble() ?? 0;
            // תמונה מסובבת 90°: רוחב = גובה המסגרת המקורית — מחזירים ליחידות אחידות (פיקסלים)
            final w = image.height.toDouble(), h = image.width.toDouble();
            final raw = (f['pts'] as Map?) ?? const {};
            final pts = <String, Pt>{
              for (final e in raw.entries)
                if (e.value is List && (e.value as List).length >= 2)
                  '${e.key}': Pt(((e.value as List)[0] as num).toDouble() * w, ((e.value as List)[1] as num).toDouble() * h),
            };
            _emitFaceId(faceVector(pts), Rect.fromLTWH(n('x'), n('y'), n('w'), n('h')), now,
                frontal: n('yaw').abs() < 15);
          }
        case CameraMode.face || CameraMode.expressions when Platform.isIOS:
          _busy = true;
          final p = image.planes.first;
          final f = await VisionHand.face(p.bytes, image.width, image.height, p.bytesPerRow, orientation: _iosOrient);
          if (f == null) {
            _out.add(const VisionResult(Gesture.none, detail: 'לא רואים פנים'));
          } else {
            double n(String k, [double d = 0]) => (f[k] as num?)?.toDouble() ?? d;
            // Vision רואה את התמונה המשוקפת (מצלמה קדמית) — הופכים סימנים/צדדים כדי שיתאים ל-ML Kit
            final m = frontCamera ? -1.0 : 1.0;
            // הטיה לפי העיניים (התמונה כאן משוקפת → הופכים); בלי עיניים — הזווית של Vision
            final eyes = (f['pts'] as Map?) ?? const {};
            Pt? eye(String k) => eyes[k] is List && (eyes[k] as List).length >= 2
                ? Pt(((eyes[k] as List)[0] as num).toDouble() * image.height, ((eyes[k] as List)[1] as num).toDouble() * image.width)
                : null;
            final roll = (leanFromEyes(eye('le'), eye('re')) ?? n('roll')) * m, yaw = n('yaw') * m, pitch = n('pitch');
            final le = (f[frontCamera ? 'rightEye' : 'leftEye'] as num?)?.toDouble();
            final re = (f[frontCamera ? 'leftEye' : 'rightEye'] as num?)?.toDouble();
            final g = mode == CameraMode.face
                ? classifyFace(roll: roll, pitch: pitch, yaw: yaw, mirrored: frontCamera)
                : classifyExpression(smile: (f['smile'] as num?)?.toDouble(), leftEye: le, rightEye: re);
            _out.add(VisionResult(g,
                detail: _faceDetail(g),
                headTilt: headTiltFromRoll(roll, mirrored: frontCamera),
                faceBox: Rect.fromLTWH(n('x'), n('y'), n('w'), n('h'))));
          }
        case CameraMode.faceId:
          _busy = true;
          _face ??= FaceDetector(options: FaceDetectorOptions(enableClassification: true, enableLandmarks: true, performanceMode: FaceDetectorMode.fast));
          final faces = await _face!.processImage(_input(image, c));
          if (faces.isEmpty) {
            _emitFaceId(null, null, now, frontal: false);
          } else {
            final f = faces.reduce((a, b) => a.boundingBox.width >= b.boundingBox.width ? a : b);
            Pt? lmk(FaceLandmarkType t) {
              final q = f.landmarks[t]?.position;
              return q == null ? null : Pt(q.x.toDouble(), q.y.toDouble());
            }
            final pts = <String, Pt>{
              for (final (k, t) in [
                ('le', FaceLandmarkType.leftEye), ('re', FaceLandmarkType.rightEye), ('nose', FaceLandmarkType.noseBase),
                ('ml', FaceLandmarkType.leftMouth), ('mr', FaceLandmarkType.rightMouth), ('mb', FaceLandmarkType.bottomMouth),
                ('lc', FaceLandmarkType.leftCheek), ('rc', FaceLandmarkType.rightCheek),
              ])
                if (lmk(t) != null) k: lmk(t)!,
            };
            _emitFaceId(faceVector(pts), _normBox(f.boundingBox, image, c), now, frontal: (f.headEulerAngleY ?? 0).abs() < 15);
          }
        case CameraMode.face:
        case CameraMode.expressions:
          _busy = true;
          _face ??= FaceDetector(options: FaceDetectorOptions(enableClassification: true, enableLandmarks: true, performanceMode: FaceDetectorMode.fast));
          final faces = await _face!.processImage(_input(image, c));
          if (faces.isEmpty) {
            _out.add(const VisionResult(Gesture.none, detail: 'לא רואים פנים'));
          } else {
            final f = faces.first;
            Pt? eye(FaceLandmarkType t) {
              final q = f.landmarks[t]?.position;
              return q == null ? null : Pt(q.x.toDouble(), q.y.toDouble());
            }
            // ב-ML Kit זווית Z חיובית = נגד כיוון השעון, כלומר הראש נוטה לשמאל התמונה — לכן מינוס
            final lean = leanFromEyes(eye(FaceLandmarkType.leftEye), eye(FaceLandmarkType.rightEye)) ?? -(f.headEulerAngleZ ?? 0);
            final g = mode == CameraMode.face
                ? classifyFace(roll: lean, pitch: f.headEulerAngleX ?? 0, yaw: f.headEulerAngleY ?? 0, mirrored: frontCamera)
                : classifyExpression(smile: f.smilingProbability, leftEye: f.leftEyeOpenProbability, rightEye: f.rightEyeOpenProbability);
            _out.add(VisionResult(g,
                detail: _faceDetail(g),
                headTilt: headTiltFromRoll(lean, mirrored: frontCamera),
                faceBox: _normBox(f.boundingBox, image, c)));
          }
        case CameraMode.pose || CameraMode.jump when Platform.isIOS:
          _busy = true;
          final p = image.planes.first;
          final body = await VisionHand.pose(p.bytes, image.width, image.height, p.bytesPerRow, orientation: _iosOrient);
          if (body == null) {
            _out.add(const VisionResult(Gesture.none, detail: 'לא רואים גוף'));
          } else {
            // לציור: כמו שרואים במסך. לזיהוי: כמו ML Kit — לא משוקף, צד אמיתי של הגוף, ביחידות "פיקסלים"
            final screenPose = <String, Pt>{};
            final pts = <String, Pt>{};
            for (final e in body.entries) {
              if (e.value.$3 < 0.3) continue;
              final key = frontCamera ? (_swapSide[e.key] ?? e.key) : e.key;
              screenPose[key] = Pt(e.value.$1, e.value.$2);
              final u = _unmirror(e.value.$1, e.value.$2);
              pts[key] = Pt(u.x * 1000, u.y * 1000);
            }
            final move = classifyPoseMove(pts);
            final ls = pts['ls'], rs = pts['rs'];
            if (mode == CameraMode.pose) {
              final lw = pts['lw'], rw = pts['rw'];
              _out.add(VisionResult(
                move != null ? Gesture.none : classifyPose(lWrist: lw, rWrist: rw, lShoulder: ls, rShoulder: rs, mirrored: frontCamera),
                detail: move != null ? poseMoveNames[move]! : 'רואים גוף',
                poseMove: move,
                armL: armAngle(ls, lw),
                armR: armAngle(rs, rw),
                pose: screenPose,
              ));
            } else {
              final lh = pts['lh'], rh = pts['rh'];
              if (ls != null && rs != null && lh != null && rh != null) {
                final jumped = jump.update(hipY: (lh.y + rh.y) / 2, shoulderWidth: (ls.x - rs.x).abs());
                _out.add(VisionResult(jumped ? Gesture.openHand : Gesture.none, detail: 'קפיצות: ${jump.jumps}', jumped: jumped, pose: screenPose));
              } else {
                _out.add(VisionResult(Gesture.none, detail: 'עומדים כך שכל הגוף בתמונה', pose: screenPose));
              }
            }
          }
        case CameraMode.pose:
        case CameraMode.jump:
          _busy = true;
          _pose ??= PoseDetector(options: PoseDetectorOptions(mode: PoseDetectionMode.stream));
          final poses = await _pose!.processImage(_input(image, c));
          if (poses.isEmpty) {
            _out.add(const VisionResult(Gesture.none, detail: 'לא רואים גוף'));
          } else {
            final p = poses.first.landmarks;
            Pt? pt(PoseLandmarkType t) => p[t] == null ? null : Pt(p[t]!.x, p[t]!.y);
            final screenPose = _normPose(p, image, c);
            final move = classifyPoseMove({
              for (final e in _poseKeys.entries)
                if (p[e.key] != null && p[e.key]!.likelihood > 0.4) e.value: Pt(p[e.key]!.x, p[e.key]!.y),
            });
            final ls = pt(PoseLandmarkType.leftShoulder), rs = pt(PoseLandmarkType.rightShoulder);
            if (mode == CameraMode.pose) {
              final lw = pt(PoseLandmarkType.leftWrist), rw = pt(PoseLandmarkType.rightWrist);
              _out.add(VisionResult(
                move != null ? Gesture.none : classifyPose(lWrist: lw, rWrist: rw, lShoulder: ls, rShoulder: rs, mirrored: frontCamera),
                detail: move != null ? poseMoveNames[move]! : 'רואים גוף',
                poseMove: move,
                armL: armAngle(ls, lw),
                armR: armAngle(rs, rw),
                pose: screenPose,
              ));
            } else {
              final lh = pt(PoseLandmarkType.leftHip), rh = pt(PoseLandmarkType.rightHip);
              if (ls != null && rs != null && lh != null && rh != null) {
                final jumped = jump.update(hipY: (lh.y + rh.y) / 2, shoulderWidth: (ls.x - rs.x).abs());
                _out.add(VisionResult(jumped ? Gesture.openHand : Gesture.none, detail: 'קפיצות: ${jump.jumps}', jumped: jumped, pose: screenPose));
              }
            }
          }
        case CameraMode.cards:
          _busy = true;
          final List<String?> codes;
          if (Platform.isIOS) {
            final p = image.planes.first;
            codes = await VisionHand.qr(p.bytes, image.width, image.height, p.bytesPerRow, orientation: _iosOrient);
          } else {
            _cards ??= BarcodeScanner(formats: [BarcodeFormat.qrCode]);
            codes = [for (final b in await _cards!.processImage(_input(image, c))) b.rawValue];
          }
          final card = codes.isEmpty ? null : cardFromQr(codes.first);
          if (codes.isEmpty) {
            _out.add(const VisionResult(Gesture.none, detail: 'מחפשים כרטיס'));
          } else if (card == null) {
            _out.add(const VisionResult(Gesture.none, detail: 'זה לא כרטיס Robokeff'));
          } else {
            // כרטיס חדש מופיע פעם אחת; אותו כרטיס שוב רק אחרי שהוא יצא מהתמונה או אחרי 4 שניות
            final fresh = card.code != _lastCard || now.difference(_lastCardAt).inSeconds >= 4;
            _lastCard = card.code;
            _lastCardAt = now;
            _out.add(VisionResult(card.isProgram ? Gesture.none : card.gesture!, detail: '${card.name}: ${card.action}', card: fresh ? card : null));
          }
          if (codes.isEmpty) _lastCard = null;
      }
    } catch (_) {
      // מסגרת שנכשלה — מדלגים
    } finally {
      _busy = false;
    }
  }

  /// "מי זה?": האנשים שהרובוט מכיר (ה-UI מעדכן).
  List<FaceProfile> faceProfiles = [];
  List<double>? _faceAvg; // ממוצע נע — יציבות לפני זיהוי
  String? _lastFaceCode;
  /// מי זוהה אחרון (לסימון ✅ ברשימה).
  String? lastFaceName;
  DateTime _lastFaceAt = DateTime(2000);

  void _emitFaceId(List<double>? v, Rect? box, DateTime now, {required bool frontal}) {
    if (v == null || !frontal) {
      _faceAvg = null;
      _out.add(VisionResult(Gesture.none, detail: v == null ? 'לא רואים פנים' : 'הסתכלו ישר למצלמה', faceBox: box));
      return;
    }
    final a = _faceAvg;
    _faceAvg = a == null || a.length != v.length ? v : [for (var i = 0; i < v.length; i++) v[i] < 0 || a[i] < 0 ? v[i] : a[i] * 0.7 + v[i] * 0.3];
    final m = matchFace(_faceAvg!, faceProfiles);
    RobotCard? card;
    if (m != null) {
      final code = m.$1.card.code;
      final fresh = code != _lastFaceCode || now.difference(_lastFaceAt).inSeconds >= 6;
      _lastFaceCode = code;
      _lastFaceAt = now;
      if (fresh) card = m.$1.card;
    } else {
      _lastFaceCode = null;
    }
    lastFaceName = m?.$1.name;
    _out.add(VisionResult(Gesture.none,
        detail: m == null ? (faceProfiles.isEmpty ? 'עוד לא למדתי אף אחד — "+ פנים"' : 'פנים לא מוכרות') : 'זה ${m.$1.name}! 😊',
        faceBox: box,
        faceVec: v,
        faceName: m?.$1.name,
        card: card));
  }

  /// אייפון: התמונה מהמצלמה מגיעה לרוחב — Vision מסובב אותה 90° עם כיוון השעון (‎.right).
  static const _iosOrient = 6;

  /// אייפון: תמונת המצלמה הקדמית משוקפת; מחזירים נקודה "לא משוקפת" (כמו באנדרואיד).
  Pt _unmirror(double x, double y) => Pt(frontCamera ? 1 - x : x, y);

  static const _swapSide = {
    'ls': 'rs', 'rs': 'ls', 'le': 're', 're': 'le', 'lw': 'rw', 'rw': 'lw',
    'lh': 'rh', 'rh': 'lh', 'lk': 'rk', 'rk': 'lk', 'la': 'ra', 'ra': 'la',
  };

  String _faceDetail(Gesture g) => mode == CameraMode.expressions
      ? switch (g) {
          Gesture.openHand => 'חיוך!',
          Gesture.fist => 'עיניים עצומות',
          Gesture.handLeft || Gesture.handRight => 'קריצה',
          Gesture.none => 'רואים פנים',
        }
      : switch (g) {
        Gesture.handLeft => 'הראש פונה שמאלה',
        Gesture.handRight => 'הראש פונה ימינה',
        Gesture.fist => 'מסתכלים למטה',
        Gesture.openHand => 'מבט למעלה',
        Gesture.none => 'ראש ישר',
      };

  /// מסגרת מ-ML Kit (פיקסלים בתמונה המסובבת) → 0..1 כמו שרואים בתצוגה (משוקפת במצלמה קדמית).
  Rect _normBox(Rect r, CameraImage i, CameraController c) {
    final rot = frameRotation(c);
    final w = (rot == 90 || rot == 270) ? i.height.toDouble() : i.width.toDouble();
    final h = (rot == 90 || rot == 270) ? i.width.toDouble() : i.height.toDouble();
    var l = r.left / w, rr = r.right / w;
    if (frontCamera) {
      final t = l;
      l = 1 - rr;
      rr = 1 - t;
    }
    return Rect.fromLTRB(l.clamp(0, 1), (r.top / h).clamp(0, 1), rr.clamp(0, 1), (r.bottom / h).clamp(0, 1));
  }

  static const _poseKeys = {
    PoseLandmarkType.nose: 'nose',
    PoseLandmarkType.leftShoulder: 'ls',
    PoseLandmarkType.rightShoulder: 'rs',
    PoseLandmarkType.leftElbow: 'le',
    PoseLandmarkType.rightElbow: 're',
    PoseLandmarkType.leftWrist: 'lw',
    PoseLandmarkType.rightWrist: 'rw',
    PoseLandmarkType.leftHip: 'lh',
    PoseLandmarkType.rightHip: 'rh',
    PoseLandmarkType.leftKnee: 'lk',
    PoseLandmarkType.rightKnee: 'rk',
    PoseLandmarkType.leftAnkle: 'la',
    PoseLandmarkType.rightAnkle: 'ra',
  };

  /// נקודות הגוף → 0..1 כמו בתצוגה (מסובב ומשוקף כמו מסגרת הפנים).
  Map<String, Pt> _normPose(Map<PoseLandmarkType, PoseLandmark> p, CameraImage i, CameraController c) {
    final rot = frameRotation(c);
    final w = (rot == 90 || rot == 270) ? i.height.toDouble() : i.width.toDouble();
    final h = (rot == 90 || rot == 270) ? i.width.toDouble() : i.height.toDouble();
    return {
      for (final e in _poseKeys.entries)
        if (p[e.key] != null && (p[e.key]!.likelihood) > 0.4)
          e.value: Pt(frontCamera ? 1 - p[e.key]!.x / w : p[e.key]!.x / w, p[e.key]!.y / h),
    };
  }

  static String _colorName(CardColor c) => switch (c) {
        CardColor.green => 'ירוק',
        CardColor.red => 'אדום',
        CardColor.blue => 'כחול',
        CardColor.yellow => 'צהוב',
        CardColor.none => 'לא רואים צבע ברור',
      };

  static YuvFrame _yuv(CameraImage i) {
    if (i.format.group == ImageFormatGroup.bgra8888) {
      final p = i.planes.first;
      return YuvFrame.fromBgra(p.bytes, i.width, i.height, p.bytesPerRow);
    }
    final y = i.planes[0], u = i.planes[1], v = i.planes[2];
    return YuvFrame(i.width, i.height, y.bytes, u.bytes, v.bytes,
        yRow: y.bytesPerRow, uvRow: u.bytesPerRow, uvPixel: u.bytesPerPixel ?? 1);
  }

  /// YUV420 (3 מישורים) → NV21 בשביל ML Kit.
  static Uint8List toNv21(CameraImage i) {
    final w = i.width, h = i.height;
    final out = Uint8List(w * h + 2 * ((w + 1) ~/ 2) * ((h + 1) ~/ 2));
    final y = i.planes[0];
    var o = 0;
    for (var row = 0; row < h; row++) {
      out.setRange(o, o + w, y.bytes, row * y.bytesPerRow);
      o += w;
    }
    final u = i.planes[1], v = i.planes[2];
    final ps = u.bytesPerPixel ?? 1;
    for (var row = 0; row < h ~/ 2; row++) {
      for (var col = 0; col < w ~/ 2; col++) {
        final idx = row * u.bytesPerRow + col * ps;
        out[o++] = v.bytes[idx];
        out[o++] = u.bytes[idx];
      }
    }
    return out;
  }

  InputImage _input(CameraImage i, CameraController c) {
    final rotation = InputImageRotationValue.fromRawValue(frameRotation(c)) ?? InputImageRotation.rotation0deg;
    if (i.format.group == ImageFormatGroup.bgra8888) {
      // אייפון: ML Kit מקבל BGRA ישירות
      final p = i.planes.first;
      return InputImage.fromBytes(
        bytes: p.bytes,
        metadata: InputImageMetadata(size: Size(i.width.toDouble(), i.height.toDouble()), rotation: rotation, format: InputImageFormat.bgra8888, bytesPerRow: p.bytesPerRow),
      );
    }
    return InputImage.fromBytes(
      bytes: toNv21(i),
      metadata: InputImageMetadata(size: Size(i.width.toDouble(), i.height.toDouble()), rotation: rotation, format: InputImageFormat.nv21, bytesPerRow: i.width),
    );
  }

  Future<void> stop() async {
    final c = controller;
    controller = null;
    try {
      if (c != null && c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    await _handSub?.cancel();
    _hand?.dispose();
    _hand = null;
    await _face?.close();
    await _pose?.close();
    await _cards?.close();
    _face = null;
    _pose = null;
    _cards = null;
    await c?.dispose();
  }

  void dispose() {
    stop();
    _out.close();
  }
}
