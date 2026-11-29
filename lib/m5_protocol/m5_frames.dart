import 'dart:typed_data';

/// מבנה מסגרת M5 כפי שנצפה בלוגים (20 בייטים, ללא checksum):
/// [0]=0x86 [1]=0xAB [2]=0x14 [3]=קטגוריה [4]=op [5]=אורך מידע/param [6..18]=מידע [19]=0xCF
/// אומת: זיהוי בלבד. פקודות מנועים — pending hardware verification.
class M5Frames {
  static const head0 = 0x86, head1 = 0xAB, tail = 0xCF, length = 20, category = 0xE8;
  static const serviceShort = 'ffe0';
  static const characteristicShort = 'ffe1';
  static const service128 = '0000ffe0-0000-1000-8000-00805f9b34fb';
  static const characteristic128 = '0000ffe1-0000-1000-8000-00805f9b34fb';

  static Uint8List build(int op, {int param = 0, int cat = category}) {
    final f = Uint8List(length);
    f[0] = head0;
    f[1] = head1;
    f[2] = length;
    f[3] = cat;
    f[4] = op;
    f[5] = param;
    f[19] = tail;
    return f;
  }

  /// בקשת זיהוי (מהקוד הקודם, נבדק בחיבור).
  static Uint8List identifyRequest() => build(0x80, param: 0x10);
}

class M5Frame {
  final Uint8List raw;
  const M5Frame(this.raw);
  int get category => raw[3];
  int get op => raw[4];
  int get payloadLength => raw[5] > 13 ? 13 : raw[5];
  Uint8List get payload => Uint8List.sublistView(raw, 6, 6 + payloadLength);
  String get text => String.fromCharCodes(payload.where((b) => b >= 0x20 && b < 0x7f));
}

class M5Identity {
  final String id, version, variant;
  const M5Identity(this.id, this.version, this.variant);
  @override
  String toString() => id;
}

/// מזהה תשובת זיהוי בשתי הצורות המוכרות.
M5Identity? identifyFrame(M5Frame f) {
  final t = f.text.trim();
  final m = RegExp(r'^M5V(\d{3})B([A-Z]*)').firstMatch(t);
  if (m != null) return M5Identity(t, m.group(1)!, m.group(2) ?? '');
  String asc(int a, int b) => String.fromCharCodes(f.raw.sublist(a, b).where((x) => x >= 0x20 && x < 0x7f)).trim();
  if (asc(6, 8) == 'M5' && asc(9, 12) == 'BT') return M5Identity(t, '', 'BT');
  return null;
}

/// מפרק זרם בייטים למסגרות; מסנכרן מחדש אחרי רעש; מעביר טקסט (למשל ">>> ").
class M5FrameParser {
  final void Function(M5Frame) onFrame;
  final void Function(String)? onText;
  final List<int> _buf = [];
  M5FrameParser({required this.onFrame, this.onText});

  void push(List<int> bytes) {
    _buf.addAll(bytes);
    if (_buf.length > 4096) _buf.removeRange(0, _buf.length - 4096);
    while (true) {
      var start = -1;
      for (var i = 0; i + 1 < _buf.length; i++) {
        if (_buf[i] == M5Frames.head0 && _buf[i + 1] == M5Frames.head1) {
          start = i;
          break;
        }
      }
      if (start < 0) {
        final keep = _buf.isNotEmpty && _buf.last == M5Frames.head0 ? 1 : 0;
        final junk = _buf.sublist(0, _buf.length - keep);
        _buf.removeRange(0, _buf.length - keep);
        _text(junk);
        return;
      }
      if (start > 0) {
        _text(_buf.sublist(0, start));
        _buf.removeRange(0, start);
      }
      if (_buf.length < 3) return;
      if (_buf[2] != M5Frames.length) {
        _buf.removeRange(0, 2);
        continue;
      }
      if (_buf.length < M5Frames.length) return;
      if (_buf[M5Frames.length - 1] != M5Frames.tail) {
        _buf.removeRange(0, 2);
        continue;
      }
      final raw = Uint8List.fromList(_buf.sublist(0, M5Frames.length));
      _buf.removeRange(0, M5Frames.length);
      onFrame(M5Frame(raw));
    }
  }

  void _text(List<int> b) {
    if (b.isEmpty || onText == null) return;
    final s = String.fromCharCodes(b.where((x) => x == 10 || (x >= 0x20 && x < 0x7f)));
    if (s.trim().isNotEmpty) onText!(s);
  }
}
