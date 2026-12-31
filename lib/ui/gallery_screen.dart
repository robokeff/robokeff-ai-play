import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../blocks/blocks.dart';
import '../main.dart';
import '../media/led_drawing.dart';
import '../media/melody.dart';
import '../media/tone_player.dart';
import 'blocks_screen.dart' show loadPrograms, savePrograms;
import 'theme.dart';

List<LedDrawing> loadDrawings() => LedDrawing.decodeLibrary(app.pins.prefs.getString(LedDrawing.storageKey));
Future<void> saveDrawings(List<LedDrawing> l) => app.pins.prefs.setString(LedDrawing.storageKey, LedDrawing.encodeLibrary(l));
List<Melody> loadMelodies() => Melody.decodeLibrary(app.pins.prefs.getString(Melody.storageKey));
Future<void> saveMelodies(List<Melody> l) => app.pins.prefs.setString(Melody.storageKey, Melody.encodeLibrary(l));

/// שמירה למאגר המשותף: שואלים את סיסמת הניהול של האתר ושומרים לכולם. true = נשמר.
/// הסיסמה לא נשמרת בטלפון.
Future<bool> askAndShare(BuildContext context, String name, Future<String?> Function(String password) save) async {
  final done = await showDialog<bool>(context: context, builder: (_) => _ShareDialog(name: name, save: save));
  return done == true;
}

class _ShareDialog extends StatefulWidget {
  final String name;
  final Future<String?> Function(String password) save;
  const _ShareDialog({required this.name, required this.save});
  @override
  State<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends State<_ShareDialog> {
  final _pass = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    if (_pass.text.isEmpty) {
      setState(() => _error = 'חסרה סיסמת ניהול');
      return;
    }
    setState(() => _busy = true);
    final err = await widget.save(_pass.text);
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('שמירת "${widget.name}" לכולם'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('יופיע אצל כולם, באפליקציה ובאתר קליקסכיף.'),
          TextField(
            controller: _pass,
            obscureText: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: 'סיסמת הניהול של האתר', errorText: _error),
            onSubmitted: (_) => _go(),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ביטול')),
          FilledButton(onPressed: _busy ? null : _go, child: const Text('שמירה לכולם')),
        ],
      );
}

/// הוספת בלוק לתוכנית קיימת (לא מפעיל את הרובוט).
Future<void> addBlockToProgram(BuildContext context, Block block) async {
  final programs = loadPrograms();
  final chosen = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        const Padding(padding: EdgeInsets.all(12), child: Text('לאיזו תוכנית להוסיף?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        for (final (i, p) in programs.indexed) ListTile(leading: const Icon(Icons.extension), title: Text(p.name), onTap: () => Navigator.pop(c, i)),
      ]),
    ),
  );
  if (chosen == null) return;
  programs[chosen].blocks.add(block);
  await savePrograms(programs);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('נוסף לתוכנית "${programs[chosen].name}" ✓')));
  }
}

class GalleryScreen extends StatefulWidget {
  final int initialTab;
  const GalleryScreen({super.key, this.initialTab = 0});
  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  @override
  void initState() {
    super.initState();
    app.shared.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('גלריית ציורים ומנגינות'),
          bottom: const TabBar(tabs: [Tab(icon: Icon(Icons.grid_on), text: 'ציורי לד'), Tab(icon: Icon(Icons.music_note), text: 'מנגינות')]),
        ),
        body: const TabBarView(children: [_DrawingTab(), _MelodyTab()]),
      ),
    );
  }
}

// ============================ ציורים ============================

/// תצוגה קטנה של ציור.
class LedPreview extends StatelessWidget {
  final LedDrawing d;
  final double cell;
  const LedPreview(this.d, {super.key, this.cell = 9});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.all(cell * 0.4),
        decoration: BoxDecoration(color: const Color(0xFF29194C), borderRadius: BorderRadius.circular(cell * 0.8)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var y = 0; y < LedDrawing.height; y++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var x = 0; x < LedDrawing.width; x++)
                  Container(
                    width: cell,
                    height: cell,
                    margin: EdgeInsets.all(cell * 0.1),
                    decoration: BoxDecoration(color: d.at(x, y) ? Colors.white : const Color(0xFF604298), borderRadius: BorderRadius.circular(cell * 0.2)),
                  ),
              ]),
          ]),
        ),
      );
}

class _DrawingTab extends StatefulWidget {
  const _DrawingTab();
  @override
  State<_DrawingTab> createState() => _DrawingTabState();
}

class _DrawingTabState extends State<_DrawingTab> {
  List<bool> px = List.filled(35, false);
  final _history = <List<bool>>[];
  final _name = TextEditingController(text: 'הציור שלי');
  double seconds = 2;
  late List<LedDrawing> mine = loadDrawings();
  bool _paintValue = true;
  int? _lastCell;
  final _gridKey = GlobalKey();

  LedDrawing get current => LedDrawing(_name.text, px);

  void _snap() {
    _history.add([...px]);
    if (_history.length > 50) _history.removeAt(0);
  }

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  int? _cellAt(Offset local) {
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final w = box.size.width / LedDrawing.width, h = box.size.height / LedDrawing.height;
    final x = (local.dx / w).floor(), y = (local.dy / h).floor();
    if (x < 0 || y < 0 || x >= LedDrawing.width || y >= LedDrawing.height) return null;
    return y * LedDrawing.width + x;
  }

  void _start(Offset p) {
    final i = _cellAt(p);
    if (i == null) return;
    _snap();
    _paintValue = !px[i];
    _lastCell = i;
    setState(() => px[i] = _paintValue);
  }

  void _drag(Offset p) {
    final i = _cellAt(p);
    if (i == null || i == _lastCell) return;
    _lastCell = i;
    setState(() => px[i] = _paintValue);
  }

  void _load(LedDrawing d) {
    _snap();
    setState(() {
      px = [...d.pixels];
      _name.text = d.name;
    });
  }

  Future<void> _save() async {
    final d = current;
    final i = mine.indexWhere((x) => x.name == d.name);
    if (i >= 0) {
      mine[i] = d;
    } else {
      if (mine.length >= LedDrawing.maxItems) { _say('הגלריה מלאה: עד 100 ציורים'); return; }
      mine.add(d);
    }
    await saveDrawings(mine);
    setState(() {});
    _say('נשמר בגלריה ✓');
  }

  Future<void> _showOnRobot() async {
    if (!app.m5.isConnected) { _say('הרובוט לא מחובר. מתחברים במסך "רובוט M5".'); return; }
    try {
      await app.m5.runProgram('import rcu\n${current.python(seconds)}\n');
      _say('הציור מוצג על הרובוט ✓');
    } catch (e) {
      _say('שגיאה: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget tool(IconData i, String t, VoidCallback f) => OutlinedButton.icon(onPressed: f, icon: Icon(i, size: 18), label: Text(t));
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      TextField(controller: _name, maxLength: 80, decoration: const InputDecoration(labelText: 'שם הציור')),
      const SizedBox(height: 6),
      Center(
        child: AspectRatio(
          aspectRatio: 7 / 5,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xFF29194C), borderRadius: BorderRadius.circular(16)),
              child: GestureDetector(
                onPanDown: (d) => _start(d.localPosition),
                onPanUpdate: (d) => _drag(d.localPosition),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(key: _gridKey, children: [
                    for (var y = 0; y < 5; y++)
                      Expanded(
                        child: Row(children: [
                          for (var x = 0; x < 7; x++)
                            Expanded(
                              child: Semantics(
                                label: 'נקודה ${y * 7 + x + 1} ${px[y * 7 + x] ? 'דולקת' : 'כבויה'}',
                                child: Container(
                                  margin: const EdgeInsets.all(3),
                                  decoration: BoxDecoration(
                                    color: px[y * 7 + x] ? Colors.white : const Color(0xFF604298),
                                    borderRadius: BorderRadius.circular(6),
                                    boxShadow: px[y * 7 + x] ? const [BoxShadow(color: Color(0x88FFFFFF), blurRadius: 8)] : null,
                                  ),
                                ),
                              ),
                            ),
                        ]),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Text('לוחצים או גוררים כדי לצייר', textAlign: TextAlign.center, style: TextStyle(color: RK.muted, fontSize: 13)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
        tool(Icons.undo, 'ביטול', () {
          if (_history.isEmpty) return;
          setState(() => px = _history.removeLast());
        }),
        tool(Icons.layers_clear, 'ניקוי', () {
          _snap();
          setState(() => px = List.filled(35, false));
        }),
        tool(Icons.invert_colors, 'היפוך אור', () {
          _snap();
          setState(() => px = current.inverted().pixels.toList());
        }),
        tool(Icons.flip, 'שיקוף אופקי', () {
          _snap();
          setState(() => px = current.flipped(horizontal: true).pixels.toList());
        }),
        tool(Icons.flip, 'שיקוף אנכי', () {
          _snap();
          setState(() => px = current.flipped(horizontal: false).pixels.toList());
        }),
      ]),
      const SizedBox(height: 8),
      Row(children: [
        const Text('זמן תצוגה'),
        Expanded(child: Slider(min: 0.5, max: 20, divisions: 39, value: seconds, label: '$seconds ש׳', onChanged: (v) => setState(() => seconds = (v * 2).round() / 2))),
        Text('${seconds % 1 == 0 ? seconds.toInt() : seconds} ש׳'),
      ]),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('שמירה בגלריה')),
        FilledButton.tonalIcon(onPressed: _showOnRobot, icon: const Icon(Icons.smart_toy), label: const Text('הצגה על הרובוט')),
        FilledButton.tonalIcon(
          onPressed: () => addBlockToProgram(context, Block(BlockType.drawing, drawing: current, showSeconds: seconds)),
          icon: const Icon(Icons.add),
          label: const Text('הוספה לתוכנית'),
        ),
        FilledButton.tonalIcon(
          onPressed: () async {
            if (!px.contains(true)) { _say('הציור ריק. ציירו משהו קודם.'); return; }
            final d = current;
            if (await askAndShare(context, d.name, (p) => app.shared.addDrawing(p, d)) && mounted) _say('נשמר במאגר המשותף ✓');
          },
          icon: const Icon(Icons.public),
          label: const Text('למאגר המשותף'),
        ),
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: jsonEncode(current.toJson())));
            _say('קובץ הציור הועתק — אפשר להדביק בוואטסאפ או במייל');
          },
          icon: const Icon(Icons.copy),
          label: const Text('העתקת קובץ ציור'),
        ),
        TextButton.icon(
          onPressed: () async {
            final t = (await Clipboard.getData('text/plain'))?.text;
            try {
              _load(LedDrawing.fromJson(jsonDecode(t ?? '') as Map<String, dynamic>));
              _say('הציור נטען ✓');
            } catch (_) {
              _say('נדרש קובץ ציור Robokeff תקין: 7 עמודות × 5 שורות, 35 נקודות');
            }
          },
          icon: const Icon(Icons.paste),
          label: const Text('הדבקת קובץ ציור'),
        ),
      ]),
      const SizedBox(height: 18),
      const Text('הציורים שלי', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      if (mine.isEmpty) Text('עוד אין ציורים שמורים.', style: TextStyle(color: RK.muted)),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final d in mine)
          InkWell(
            onTap: () => _load(d),
            onLongPress: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text('למחוק את "${d.name}"?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
                    FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('מחיקה')),
                  ],
                ),
              );
              if (ok != true) return;
              mine.remove(d);
              await saveDrawings(mine);
              setState(() {});
            },
            child: Column(children: [LedPreview(d, cell: 8), const SizedBox(height: 4), Text(d.name, style: const TextStyle(fontSize: 13))]),
          ),
      ]),
      if (mine.isNotEmpty) Text('לחיצה ארוכה על ציור — מחיקה', style: TextStyle(color: RK.muted, fontSize: 12)),
      ValueListenableBuilder(
        valueListenable: app.shared.version,
        builder: (_, __, ___) => app.shared.drawings.isEmpty
            ? const SizedBox.shrink()
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 18),
                const Text('מאגר משותף', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Wrap(spacing: 10, runSpacing: 10, children: [
                  for (final d in app.shared.drawings)
                    InkWell(
                      onTap: () => _load(d),
                      child: Column(children: [LedPreview(d, cell: 8), const SizedBox(height: 4), Text(d.name, style: const TextStyle(fontSize: 13))]),
                    ),
                ]),
              ]),
      ),
      const SizedBox(height: 18),
      const Text('רעיונות להתחלה', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      Wrap(spacing: 10, runSpacing: 10, children: [
        for (final d in LedDrawing.presets)
          InkWell(
            onTap: () => _load(d),
            child: Column(children: [LedPreview(d, cell: 8), const SizedBox(height: 4), Text(d.name, style: const TextStyle(fontSize: 13))]),
          ),
      ]),
    ]);
  }
}

// ============================ מנגינות ============================

class _MelodyTab extends StatefulWidget {
  const _MelodyTab();
  @override
  State<_MelodyTab> createState() => _MelodyTabState();
}

class _MelodyTabState extends State<_MelodyTab> {
  final _name = TextEditingController(text: 'המנגינה שלי');
  int bpm = 110;
  int octave = 5;
  double beats = 1;
  List<MelodyNote> notes = [];
  late List<Melody> mine = loadMelodies();

  Melody get current => Melody(name: _name.text.trim().isEmpty ? 'המנגינה שלי' : _name.text.trim(), bpm: bpm, notes: notes);

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  void _add(MelodyNote n) {
    if (notes.length >= 128) { _say('עד 128 תווים במנגינה'); return; }
    setState(() => notes = [...notes, n]);
    // שומעים את התו שנלחץ
    TonePlayer.play(Melody(name: 'x', bpm: 120, notes: [MelodyNote(n.frequency == 0 ? 0 : n.frequency, 0.5, n.label)])).catchError((_) {});
  }

  void _load(Melody m) => setState(() {
        _name.text = m.name;
        bpm = m.bpm;
        notes = [...m.notes];
      });

  Future<void> _play() async {
    if (notes.isEmpty) { _say('הוסיפו תווים קודם'); return; }
    final err = current.validate();
    if (err != null) { _say(err); return; }
    try {
      await TonePlayer.play(current);
    } catch (e) {
      _say('לא הצלחנו לנגן: $e');
    }
  }

  Future<void> _playOnRobot() async {
    if (!app.m5.isConnected) { _say('הרובוט לא מחובר. מתחברים במסך "רובוט M5".'); return; }
    final err = current.validate();
    if (err != null) { _say(err); return; }
    try {
      await app.m5.runProgram('import rcu\n${current.pythonLines().join('\n')}\n');
      _say('המנגינה מתנגנת ברובוט ✓');
    } catch (e) {
      _say('שגיאה: $e');
    }
  }

  Future<void> _save() async {
    final m = current;
    final err = m.validate();
    if (err != null) { _say(err); return; }
    final i = mine.indexWhere((x) => x.name == m.name);
    if (i >= 0) {
      mine[i] = m;
    } else {
      if (mine.length >= Melody.maxItems) { _say('עד 100 מנגינות בגלריה'); return; }
      mine.add(m);
    }
    await saveMelodies(mine);
    setState(() {});
    _say('נשמר בגלריה ✓');
  }

  @override
  void dispose() {
    TonePlayer.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const black = {1, 3, 6, 8, 10};
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
      TextField(controller: _name, maxLength: 80, decoration: const InputDecoration(labelText: 'שם המנגינה')),
      Row(children: [
        const Text('קצב'),
        Expanded(child: Slider(min: 40, max: 240, divisions: 40, value: bpm.toDouble(), label: '$bpm', onChanged: (v) => setState(() => bpm = v.round()))),
        Text('$bpm BPM'),
      ]),
      const Text('אורך התו', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 8, children: [
        for (final (v, l) in [(0.25, 'רבע'), (0.5, 'חצי'), (1.0, 'פעמה'), (2.0, '2 פעמות'), (4.0, '4 פעמות')])
          ChoiceChip(label: Text(l), selected: beats == v, onSelected: (_) => setState(() => beats = v)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        const Text('אוקטבה', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(width: 10),
        SegmentedButton<int>(
          segments: const [ButtonSegment(value: 4, label: Text('נמוך')), ButtonSegment(value: 5, label: Text('אמצע')), ButtonSegment(value: 6, label: Text('גבוה'))],
          selected: {octave},
          onSelectionChanged: (v) => setState(() => octave = v.first),
        ),
      ]),
      const SizedBox(height: 10),
      // מקלדת
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
          for (var s = 0; s < 12; s++)
            SizedBox(
              width: 72,
              height: 64,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero,
                  backgroundColor: black.contains(s) ? const Color(0xFF14213D) : Colors.white,
                  foregroundColor: black.contains(s) ? Colors.white : const Color(0xFF14213D),
                  side: const BorderSide(color: Color(0xFFB8C3E6)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () => _add(MelodyNote(Melody.noteFrequency(s, octave), beats, Melody.noteLabel(s, octave))),
                child: Text(Melody.noteNames[s], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          SizedBox(
            width: 150,
            height: 64,
            child: OutlinedButton(onPressed: () => _add(MelodyNote(0, beats, 'הפסקה')), child: const Text('הפסקה', style: TextStyle(fontSize: 16))),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Text('תווים: ${notes.length} · ${current.totalSeconds.toStringAsFixed(1)} שניות', style: const TextStyle(fontWeight: FontWeight.w700)),
        const Spacer(),
        TextButton(onPressed: notes.isEmpty ? null : () => setState(() => notes = notes.sublist(0, notes.length - 1)), child: const Text('מחיקת אחרון')),
        TextButton(onPressed: notes.isEmpty ? null : () => setState(() => notes = []), child: const Text('ניקוי')),
      ]),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final (i, n) in notes.indexed)
          InputChip(
            label: Text('${n.label} · ${n.beats % 1 == 0 ? n.beats.toInt() : n.beats}'),
            onDeleted: () => setState(() => notes = [...notes]..removeAt(i)),
          ),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(onPressed: _play, icon: const Icon(Icons.play_arrow), label: const Text('נגינה בטלפון')),
        OutlinedButton.icon(onPressed: () => TonePlayer.stop(), icon: const Icon(Icons.stop), label: const Text('עצירה')),
        FilledButton.tonalIcon(onPressed: _playOnRobot, icon: const Icon(Icons.smart_toy), label: const Text('נגינה ברובוט')),
        FilledButton.tonalIcon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('שמירה')),
        FilledButton.tonalIcon(
          onPressed: () {
            final err = current.validate();
            if (err != null) { _say(err); return; }
            addBlockToProgram(context, Block(BlockType.melody, melody: current));
          },
          icon: const Icon(Icons.add),
          label: const Text('הוספה לתוכנית'),
        ),
        FilledButton.tonalIcon(
          onPressed: () async {
            final m = current;
            final err = m.validate();
            if (err != null) { _say(err); return; }
            if (await askAndShare(context, m.name, (p) => app.shared.addMelody(p, m)) && mounted) _say('נשמר במאגר המשותף ✓');
          },
          icon: const Icon(Icons.public),
          label: const Text('למאגר המשותף'),
        ),
        TextButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: jsonEncode(current.toJson())));
            _say('קובץ המנגינה הועתק');
          },
          icon: const Icon(Icons.copy),
          label: const Text('העתקת קובץ'),
        ),
        TextButton.icon(
          onPressed: () async {
            final t = (await Clipboard.getData('text/plain'))?.text;
            try {
              _load(Melody.fromJson(jsonDecode(t ?? '') as Map<String, dynamic>));
              _say('המנגינה נטענה ✓');
            } on FormatException catch (e) {
              _say(e.message);
            } catch (_) {
              _say('נדרש קובץ מנגינה Robokeff');
            }
          },
          icon: const Icon(Icons.paste),
          label: const Text('הדבקת קובץ'),
        ),
      ]),
      const SizedBox(height: 18),
      if (mine.isNotEmpty) ...[
        const Text('המנגינות שלי', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        for (final m in mine)
          Card(
            child: ListTile(
              leading: const Icon(Icons.music_note),
              title: Text(m.name),
              subtitle: Text('${m.notes.length} תווים · ${m.bpm} BPM'),
              onTap: () => _load(m),
              trailing: IconButton(
                tooltip: 'מחיקה',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text('למחוק את "${m.name}"?'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
                        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('מחיקה')),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  mine.remove(m);
                  await saveMelodies(mine);
                  setState(() {});
                },
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
      ValueListenableBuilder(
        valueListenable: app.shared.version,
        builder: (_, __, ___) => app.shared.melodies.isEmpty
            ? const SizedBox.shrink()
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('מאגר משותף', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                for (final m in app.shared.melodies)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.public),
                      title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${m.notes.length} תווים · ${m.bpm} BPM'),
                      onTap: () => _load(m),
                      trailing: IconButton(
                        tooltip: 'נגינה',
                        icon: const Icon(Icons.play_circle_outline),
                        onPressed: () => TonePlayer.play(m).catchError((_) {}),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
              ]),
      ),
      const Text('שירים מוכנים', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      for (final m in Melody.presets)
        Card(
          child: ListTile(
            leading: Text(m.icon ?? '🎵', style: const TextStyle(fontSize: 28)),
            title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${m.category} · ${m.credit}', style: const TextStyle(fontSize: 12)),
            onTap: () => _load(m),
            trailing: IconButton(
              tooltip: 'נגינה',
              icon: const Icon(Icons.play_circle_outline),
              onPressed: () => TonePlayer.play(m).catchError((_) {}),
            ),
          ),
        ),
    ]);
  }
}
