import 'dart:async';

import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// מאזין לדיבור (זיהוי של אנדרואיד/גוגל). ממשיך להקשיב לבד במצב "רציף".
class VoiceListener {
  // רכיב הדיבור הוא אחד לכל האפליקציה, והאירועים שלו נקבעים רק באתחול הראשון.
  // לכן מאתחלים פעם אחת ומעבירים את האירועים למאזין שפעיל עכשיו (מסך קול / משחק / בלוקים).
  static final _stt = SpeechToText();
  static bool _ready = false;
  static VoiceListener? _active;
  bool _want = false;
  String? _localeId;
  bool continuous = true;
  String lang = 'he';

  /// טקסט ששמעתי (final = סוף משפט).
  void Function(String text, bool isFinal)? onHeard;
  void Function(String status)? onStatus;

  bool get active => _want;

  // תוצאה חלקית שלא משתנה ~0.7 שניות = סוף משפט (באנדרואיד התוצאה הסופית לפעמים לא מגיעה בכלל)
  Timer? _settle, _restart;
  String _partial = '', _sentFinal = '';

  Future<String?> start() async {
    final mic = await Permission.microphone.request();
    if (!mic.isGranted) return 'צריך אישור למיקרופון כדי לשמוע פקודות.';
    final prev = _active;
    if (prev != null && prev != this) await prev.stop();
    _active = this;
    if (!_ready) {
      _ready = await _stt.initialize(
        onStatus: (s) => _active?._status(s),
        onError: (e) => _active?._error(e.errorMsg),
      );
      if (!_ready) return 'זיהוי דיבור לא זמין במכשיר. בדקו ש"Google" מותקן ושפה עברית הורדה.';
    }
    _localeId = await _pickLocale();
    _want = true;
    await _listen();
    return null;
  }

  void _status(String s) {
          // מתחילים להקשיב מחדש רק אחרי "done" — הוא מגיע אחרי התוצאה הסופית.
          // הפעלה מחדש כבר ב-"notListening" מבטלת את ההקשבה הקודמת והפקודה הולכת לאיבוד.
          if (s == 'done' && _want && continuous) {
            _restart?.cancel();
            _restart = Timer(const Duration(milliseconds: 250), _listen);
          } else if (s == 'notListening' && _want && continuous) {
            _restart?.cancel(); // גיבוי: מכשירים שלא שולחים "done"
            _restart = Timer(const Duration(milliseconds: 1800), _listen);
          } else if (s == 'done' && !continuous) {
            _want = false;
            onStatus?.call('off');
          }
  }

  void _error(String msg) {
    onStatus?.call('error:$msg');
    if (_want && continuous) {
      _restart?.cancel();
      _restart = Timer(const Duration(milliseconds: 700), _listen);
    }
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
    if (!_want || _active != this || _stt.isListening) return;
    _partial = '';
    _sentFinal = '';
    try {
      await _stt.listen(
        onResult: _onResult,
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

  void _onResult(SpeechRecognitionResult r) {
    final t = r.recognizedWords.trim();
    if (t.isEmpty) return;
    _settle?.cancel();
    if (r.finalResult) {
      if (t != _sentFinal) onHeard?.call(t, true);
      _sentFinal = '';
      _partial = '';
      return;
    }
    _partial = t;
    onHeard?.call(t, false);
    _settle = Timer(const Duration(milliseconds: 700), () {
      if (_partial == t && _sentFinal != t) {
        _sentFinal = t;
        onHeard?.call(t, true);
      }
    });
  }

  Future<void> stop() async {
    _want = false;
    _settle?.cancel();
    _restart?.cancel();
    if (_active != this) return; // מסך אחר מקשיב עכשיו — לא עוצרים לו את המיקרופון
    _active = null;
    try {
      await _stt.stop();
    } catch (_) {}
    onStatus?.call('off');
  }
}
