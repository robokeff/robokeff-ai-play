import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:robokeff_ai_play/blocks/blocks.dart';
import 'package:robokeff_ai_play/blocks/python.dart';
import 'package:robokeff_ai_play/m5_protocol/m5_repl.dart';
import 'package:robokeff_ai_play/media/led_drawing.dart';
import 'package:robokeff_ai_play/media/melody.dart';

void main() {
  group('ציורי לד', () {
    test('הקידוד זהה לאתר', () {
      final smile = LedDrawing.presets.first;
      expect(smile.name, 'חיוך');
      expect(smile.hex, '002200221c');
      expect(smile.python(2.5), 'rcu.SetDisplayPatternTime("002200221c", 2.5)');
    });
    test('פינות: הנקודה השמאלית העליונה = הביט הנמוך', () {
      final p = List<bool>.filled(35, false)..[0] = true..[34] = true;
      expect(LedDrawing('x', p).hex, '0100000040');
    });
    test('שיקוף פעמיים מחזיר את אותו ציור, ושיקוף מזיז פינה', () {
      final p = List<bool>.filled(35, false)..[0] = true;
      final d = LedDrawing('x', p);
      expect(d.flipped(horizontal: true).pixels[6], isTrue);
      expect(d.flipped(horizontal: false).pixels[28], isTrue);
      expect(d.flipped(horizontal: true).flipped(horizontal: true).pixels, d.pixels);
      expect(d.inverted().pixels.where((x) => x).length, 34);
    });
    test('קובץ ציור: שמירה וטעינה, ודחיית קבצים לא תקינים', () {
      final d = LedDrawing.presets[1];
      final back = LedDrawing.fromJson(d.toJson());
      expect(back.pixels, d.pixels);
      expect(back.name, 'לב');
      expect(() => LedDrawing.fromJson({...d.toJson(), 'width': 5}), throwsFormatException);
      expect(() => LedDrawing.fromJson({...d.toJson(), 'pixels': [true]}), throwsFormatException);
      expect(() => LedDrawing.fromJson({...d.toJson(), 'type': 'other'}), throwsFormatException);
      expect(LedDrawing.decodeLibrary(LedDrawing.encodeLibrary(LedDrawing.presets)).length, 6);
      expect(LedDrawing.decodeLibrary('junk'), isEmpty);
    });
    test('זמן תצוגה מוגבל ל-0.1–60', () {
      expect(LedDrawing.presets.first.python(0), contains(', 0.1)'));
      expect(LedDrawing.presets.first.python(999), contains(', 60)'));
    });
  });

  group('מנגינות', () {
    test('תדרים כמו באתר', () {
      expect(Melody.noteFrequency(0, 5), 523); // דו 5
      expect(Melody.noteFrequency(9, 4), 440); // לה 4
      expect(Melody.noteLabel(7, 5), 'סול 5');
    });
    test('פקודות לבקר זהות לאתר', () {
      const m = Melody(name: 't', bpm: 120, notes: [MelodyNote(523, 1, 'דו'), MelodyNote(0, 0.5, 'הפסקה'), MelodyNote(659, 0.25, 'מי')]);
      expect(m.pythonLines(), ['rcu.SetInSound(523, 500)', 'rcu.SetWaitForTime(0.25)', 'rcu.SetInSound(659, 125)']);
    });
    test('כל השירים המוכנים תקינים', () {
      expect(Melody.presets.length, 10);
      for (final m in Melody.presets) {
        expect(m.validate(), isNull, reason: m.name);
      }
      expect(Melody.presets.first.notes.first.frequency, 523);
    });
    test('בדיקות תקינות', () {
      expect(const Melody(name: 'x', bpm: 30, notes: [MelodyNote(523, 1, 'a')]).validate(), isNotNull);
      expect(const Melody(name: 'x', bpm: 100, notes: [MelodyNote(50, 1, 'a')]).validate(), isNotNull);
      expect(const Melody(name: 'x', bpm: 100, notes: [MelodyNote(523, 5, 'a')]).validate(), isNotNull);
      expect(const Melody(name: 'x', bpm: 100, notes: []).validate(), isNotNull);
    });
    test('קובץ מנגינה: שמירה וטעינה', () {
      final m = Melody.presets[2];
      final back = Melody.fromJson(m.toJson());
      expect(back.notes.length, m.notes.length);
      expect(back.bpm, m.bpm);
      expect(() => Melody.fromJson({'type': 'robokeff-melody', 'schema': 1, 'bpm': 500, 'notes': [{'frequency': 523, 'beats': 1}]}), throwsFormatException);
    });
    test('קובץ WAV לנגינה בטלפון', () {
      const m = Melody(name: 't', bpm: 120, notes: [MelodyNote(440, 1, 'לה')]);
      final w = m.toWav(sampleRate: 8000);
      expect(String.fromCharCodes(w.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(w.sublist(8, 12)), 'WAVE');
      expect(w.length, 44 + 4000 * 2); // חצי שנייה
    });
  });

  test('בלוקים של ציור ומנגינה: שמירה, תרגום לפייתון תקין', () async {
    final prog = [
      Block(BlockType.drawing, drawing: LedDrawing.presets.first, showSeconds: 2),
      Block(BlockType.repeat, times: 2, body: [Block(BlockType.melody, melody: Melody.presets.first)]),
    ];
    final back = BlockProgram.decodeAll(BlockProgram.encodeAll([BlockProgram('x', prog)])).single;
    expect(back.blocks.first.drawing!.hex, '002200221c');
    expect(back.blocks[1].body.first.melody!.notes.length, Melody.presets.first.notes.length);
    final code = BlockPython(M5MotorConfig()).compile(back.blocks);
    expect(code, contains('rcu.SetDisplayPatternTime("002200221c", 2)'));
    expect(code, contains('rcu.SetInSound(523, '));
    final py = await Process.run('python3', ['--version']);
    if (py.exitCode != 0) return;
    final f = File('${Directory.systemTemp.createTempSync('rkm').path}/m.py')..writeAsStringSync(code);
    final r = await Process.run('python3', ['-m', 'py_compile', f.path]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });
}
