import 'package:flutter/services.dart';

/// זיהוי יד באייפון/אייפד (Apple Vision). מחזיר 21 נקודות (x,y בין 0 ל-1, ראשית למעלה-שמאל)
/// באותו סדר כמו MediaPipe: שורש כף היד, אגודל (4), אצבע (4), אמה (4), קמיצה (4), זרת (4).
class VisionHand {
  static const _ch = MethodChannel('robokeff/vision_hand');

  /// [bgra] = תמונת מצלמה בפורמט BGRA8888. null = אין יד.
  static Future<List<(double, double)>?> detect(Uint8List bgra, int width, int height, int bytesPerRow) async {
    final r = await _ch.invokeMethod<List<Object?>>('detect', {
      'bytes': bgra,
      'width': width,
      'height': height,
      'bytesPerRow': bytesPerRow,
    });
    if (r == null || r.length != 42) return null;
    final v = r.cast<num>();
    return [for (var i = 0; i < 42; i += 2) (v[i].toDouble(), v[i + 1].toDouble())];
  }
}
