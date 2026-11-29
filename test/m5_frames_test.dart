import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_frames.dart';

List<int> hex(String s) => s.split(' ').map((h) => int.parse(h, radix: 16)).toList();

void main() {
  // מסגרות אמיתיות מתוך הלוגים מ-28.10.2026
  final main = hex('86 ab 14 e8 81 0d 4d 35 56 36 36 32 42 4d 41 49 4e 20 11 cf');
  final debug = hex('86 ab 14 e8 81 0d 4d 35 56 36 35 32 42 44 45 42 55 47 12 cf');
  final zeros = hex('86 ab 14 e8 87 0d 00 00 00 00 00 00 00 00 00 00 00 00 00 cf');

  test('בקשת זיהוי בנויה כמו בקוד הקודם', () {
    expect(M5Frames.identifyRequest(), [0x86, 0xab, 20, 0xe8, 0x80, 0x10, ...List.filled(13, 0), 0xcf]);
  });

  test('מזהה M5V662BMAIN', () {
    final id = identifyFrame(M5Frame(M5Frames.build(0)..setAll(0, main)))!;
    expect(id.id, 'M5V662BMAIN');
    expect(id.version, '662');
    expect(id.variant, 'MAIN');
  });

  test('מזהה M5V652BDEBUG', () {
    final id = identifyFrame(M5Frame(M5Frames.build(0)..setAll(0, debug)))!;
    expect(id.variant, 'DEBUG');
  });

  test('מסגרת אפסים איננה זיהוי', () {
    expect(identifyFrame(M5Frame(M5Frames.build(0)..setAll(0, zeros))), isNull);
  });

  test('מפרק מחבר מסגרות שהגיעו בחתיכות, ומדלג על רעש וטקסט', () {
    final frames = <M5Frame>[];
    final text = StringBuffer();
    final p = M5FrameParser(onFrame: frames.add, onText: text.write);
    final stream = [...'>>> '.codeUnits, 0x86, 0x01, ...main, ...zeros, ...debug];
    for (var i = 0; i < stream.length; i += 7) {
      p.push(stream.sublist(i, i + 7 > stream.length ? stream.length : i + 7));
    }
    expect(frames.length, 3);
    expect(frames.map((f) => f.op), [0x81, 0x87, 0x81]);
    expect(text.toString(), contains('>>>'));
  });
}
