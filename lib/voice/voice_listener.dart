import 'dart:async';

import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// מאזין לדיבור (זיהוי של אנדרואיד/גוגל). ממשיך להקשיב לבד במצב "רציף".
class VoiceListener {
  final _stt = SpeechToText();
  bool _ready = false;
  bool _want = false;
  String? _localeId;
  bool continuous = true;
  String lang = 'he';

  /// טקסט ששמעתי (final = סוף משפט).
  void Function(String text, bool isFinal)? onHeard;
  void Function(String status)? onStatus;

  bool get active => _want;

  Future<String?> start() async {
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return 'צריך אישור למיקרופון כדי לשמוע פקודות.';
    if (!_ready) {
      _ready = await _stt.initialize(
        onStatus: (s) {
          if ((s == 'done' || s == 'notListening') && _want && continuous) {
            Future.delayed(const Duration(milliseconds: 350), _listen);
          } else if (s == 'done' && !continuous) {
            _want = false;
            onStatus?.call('off');
          }
        },
        onError: (e) {
          onStatus?.call('error:${e.errorMsg}');
          if (_want && continuous) Future.delayed(const Duration(milliseconds: 700), _listen);
        },
      );
      if (!_ready) return 'זיהוי דיבור לא זמין במכשיר. בדקו ש"Google" מותקן ושפה עברית הורדה.';
    }
    _localeId = await _pickLocale();
    _want = true;
    await _listen();
    return null;
  }

  Future<String?> _pickLocale() async {
    try {
      final ls = await _stt.locales();
      final prefixes = lang == 'he' ? ['he', 'iw'] : ['en'];
      for (final p in prefixes) {
        final m = ls.where((l) => l.localeId.toLowerCase().startsWith(p)).toList();
        if (m.isNotEmpty) return m.first.localeId;
      }
    } catch (_) {}
    return lang == 'he' ? 'he_IL' : 'en_US';
  }

  Future<void> _listen() async {
    if (!_want || _stt.isListening) return;
    try {
      await _stt.listen(
        onResult: (SpeechRecognitionResult r) => onHeard?.call(r.recognizedWords, r.finalResult),
        localeId: _localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: false, listenMode: ListenMode.confirmation),
      );
      onStatus?.call('listening');
    } catch (e) {
      onStatus?.call('error:$e');
    }
  }

  Future<void> stop() async {
    _want = false;
    try {
      await _stt.stop();
    } catch (_) {}
    onStatus?.call('off');
  }
}
