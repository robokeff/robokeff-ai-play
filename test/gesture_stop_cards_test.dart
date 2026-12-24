import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/gesture_rules/gesture.dart';
import 'package:robokeff_ai_play/vision/camera_rules.dart';
import 'package:robokeff_ai_play/vision/cards.dart';
import 'package:robokeff_ai_play/vision/face_id.dart';
import 'package:robokeff_ai_play/vision/vision_hub.dart';

import 'support/rig.dart';

void main() {
  LiveTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('קפיצה: דהירה קצרה', (t) async {
      final rig = Rig(t);
    await rig.open(CameraMode.jump);
    await rig.show(none, 6, first: const VisionResult(Gesture.openHand, jumped: true));
    expect(rig.moves.first, 'drive forward');
    await rig.close();
  });

  testWidgets('מי זה?: פנים מוכרות מפעילות את הפעולה של אותו אדם', (t) async {
    final rig = Rig(t);
    await rig.open(CameraMode.faceId);
    final card = FaceProfile('1', 'דנה', const [1.0]).card;
    await rig.show(const VisionResult(Gesture.none), 1, first: VisionResult(Gesture.none, card: card));
    await rig.showUntil(const VisionResult(Gesture.none), () => rig.bot.log.isNotEmpty);
    expect(rig.moves.take(2), ['spin left', 'spin right']); // נענוע שלום
    await rig.close();
  });

  testWidgets('סימני עצירה עוצרים נסיעה בכל המצבים', (t) async {
      final rig = Rig(t);
    for (final (mode, go, stop) in [
      (CameraMode.hand, handFrame(.5), handFrame(.5, open: false)),
      (CameraMode.face, faceFrame(pitch: 20), faceFrame(pitch: -20)),
      (CameraMode.expressions, expr(smile: .9), expr(l: .1, r: .1)),
      (CameraMode.pose, pose(lw: const Pt(360, 60), rw: const Pt(240, 60)), pose()),
      (CameraMode.color, color(0, 200, 0), color(220, 20, 20)),
      (CameraMode.ball, ball(.5, .05), ball(.5, .3)),
      (CameraMode.cards, const VisionResult(Gesture.openHand), const VisionResult(Gesture.fist)),
    ]) {
      await rig.open(mode);
      await rig.show(go, 10);
      await rig.show(stop, 4);
      expect(rig.moves, ['drive forward', 'stop'], reason: mode.name);
      await rig.close();
    }
  });

  testWidgets('כל הכרטיסים: הרובוט מקבל את מה שכתוב על הכרטיס', (t) async {
      final rig = Rig(t);
    const first = {
      'FORWARD': 'drive forward', 'BACKWARD': 'drive back', 'LEFT': 'turn left 90', 'RIGHT': 'turn right 90',
      'SIGN_GREEN': 'drive forward', 'SIGN_RIGHT': 'turn right 90', 'SIGN_LEFT': 'turn left 90', 'SIGN_UTURN': 'turn right 180', 'SIGN_SLOW': 'drive forward',
      'NUM_1': 'drive forward', 'NUM_2': 'drive forward', 'NUM_3': 'drive forward', 'NUM_4': 'drive forward', 'NUM_5': 'drive forward',
      'SHAPE_CIRCLE': 'turn right 360', 'SHAPE_SQUARE': 'drive forward', 'SHAPE_TRIANGLE': 'drive forward', 'SHAPE_STAR': 'drive forward',
      'ANIMAL_RABBIT': 'drive forward', 'ANIMAL_TURTLE': 'drive forward', 'ANIMAL_SNAKE': 'spin left', 'ANIMAL_CAT': 'turn left 360',
      'ANIMAL_DOG': 'spin left', 'ANIMAL_BIRD': 'spin left', 'CHAR_ROBI': 'drive forward', 'CHAR_KEFI': 'spin left', 'CHAR_ZAP': 'drive forward', 'CHAR_LULU': 'drive forward',
    };
    for (final c in robotCards) {
      if (c.gesture == Gesture.fist) continue; // עצירה — נבדקת למעלה
      await rig.open(CameraMode.cards);
      final g = c.gesture ?? Gesture.none;
      await rig.show(VisionResult(g), 1, first: VisionResult(g, card: c));
      await rig.showUntil(VisionResult(g), () => rig.bot.log.isNotEmpty);
      final m = rig.moves;
      expect(m.isEmpty ? 'כלום' : m.first, first[c.code], reason: '${c.code}: $m');
      if (c.isProgram) expect(m.where((x) => x == 'stop'), isEmpty, reason: '${c.code} נקטע: $m');
      await rig.close();
    }
  });

}
