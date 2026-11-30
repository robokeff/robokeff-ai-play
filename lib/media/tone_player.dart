import 'package:audioplayers/audioplayers.dart';

import 'melody.dart';

/// נגינת מנגינה בטלפון (תצוגה מקדימה) — נפרד לגמרי מהרובוט.
class TonePlayer {
  static final AudioPlayer _p = AudioPlayer();

  static Future<void> play(Melody m) async {
    await _p.stop();
    await _p.play(BytesSource(m.toWav(), mimeType: 'audio/wav'));
  }

  static Future<void> stop() => _p.stop();
}
