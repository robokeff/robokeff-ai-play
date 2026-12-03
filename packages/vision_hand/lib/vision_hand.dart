import 'package:flutter/services.dart';

/// זיהוי באייפון/אייפד עם Apple Vision (בלי ML Kit).
/// [orientation] = כיוון התמונה לפי CGImagePropertyOrientation (6 = ‎.right — מסובבים 90° עם כיוון השעון).
/// כל הנקודות מנורמלות 0..1, ראשית למעלה-שמאל, בתמונה אחרי הסיבוב (כמו שמוצג במסך).
class VisionHand {
  static const _ch = MethodChannel('robokeff/vision_hand');

  static Map<String, Object> _args(Uint8List bgra, int w, int h, int bpr, int orientation) =>
      {'bytes': bgra, 'width': w, 'height': h, 'bytesPerRow': bpr, 'orientation': orientation};

  /// יד: 21 נקודות באותו סדר כמו MediaPipe. null = אין יד.
  static Future<List<(double, double)>?> detect(Uint8List bgra, int width, int height, int bytesPerRow,
      {int orientation = 1}) async {
    final r = await _ch.invokeMethod<List<Object?>>('detect', _args(bgra, width, height, bytesPerRow, orientation));
    if (r == null || r.length != 42) return null;
    final v = r.cast<num>();
    return [for (var i = 0; i < 42; i += 2) (v[i].toDouble(), v[i + 1].toDouble())];
  }

  /// פנים: x,y,w,h (מסגרת), roll/yaw/pitch במעלות, leftEye/rightEye/smile בין 0 ל-1, nose [x,y].
  static Future<Map<String, Object?>?> face(Uint8List bgra, int width, int height, int bytesPerRow,
      {int orientation = 1}) async {
    final r = await _ch.invokeMethod<Map<Object?, Object?>>('face', _args(bgra, width, height, bytesPerRow, orientation));
    return r?.map((k, v) => MapEntry('$k', v));
  }

  /// גוף: שם נקודה (nose, ls, rs, le, re, lw, rw, lh, rh, lk, rk, la, ra) → (x, y, ביטחון).
  static Future<Map<String, (double, double, double)>?> pose(Uint8List bgra, int width, int height, int bytesPerRow,
      {int orientation = 1}) async {
    final r = await _ch.invokeMethod<Map<Object?, Object?>>('pose', _args(bgra, width, height, bytesPerRow, orientation));
    if (r == null) return null;
    return {
      for (final e in r.entries)
        if (e.value is List && (e.value as List).length >= 3)
          '${e.key}': (
            ((e.value as List)[0] as num).toDouble(),
            ((e.value as List)[1] as num).toDouble(),
            ((e.value as List)[2] as num).toDouble(),
          ),
    };
  }

  /// קודי QR שנמצאו בתמונה.
  static Future<List<String>> qr(Uint8List bgra, int width, int height, int bytesPerRow, {int orientation = 1}) async {
    final r = await _ch.invokeMethod<List<Object?>>('qr', _args(bgra, width, height, bytesPerRow, orientation));
    return [for (final s in r ?? const []) '$s'];
  }
}
