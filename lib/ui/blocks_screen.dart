import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../blocks/blocks.dart';
import '../blocks/course.dart';
import '../blocks/python.dart';
import '../blocks/runner.dart';
import '../game_engine/actions.dart';
import '../gesture_rules/gesture.dart';
import '../m5_protocol/m5_repl.dart';
import '../media/hebrew_display.dart';
import '../media/led_drawing.dart';
import '../media/melody.dart';
import '../media/tone_player.dart';
import '../main.dart';
import '../robot_transport/robot_controller.dart';
import 'theme.dart';
import '../voice/voice_listener.dart';
import '../voice/voice_commands.dart';

String _key() => 'blocks_v1_${app.current?.id ?? 'guest'}';
List<LedDrawing> loadDrawingsForPalette() => LedDrawing.decodeLibrary(app.pins.prefs.getString(LedDrawing.storageKey));
List<Melody> loadMelodiesForPalette() => Melody.decodeLibrary(app.pins.prefs.getString(Melody.storageKey));
List<BlockProgram> loadPrograms() => BlockProgram.decodeAll(app.pins.prefs.getString(_key()));
Future<void> savePrograms(List<BlockProgram> ps) => app.pins.prefs.setString(_key(), BlockProgram.encodeAll(ps));

Color blockColor(BlockType t) => switch (t) {
      BlockType.action || BlockType.motorOn || BlockType.stop => const Color(0xFF2457F5),
      BlockType.turnDeg || BlockType.driveCm || BlockType.driveSync || BlockType.motorDeg => const Color(0xFF1D4ED8),
      BlockType.waitVoice || BlockType.ifVoice => const Color(0xFFDB2777),
      BlockType.led || BlockType.beep => const Color(0xFFF08A00),
      BlockType.wait || BlockType.waitUntil => const Color(0xFF0891B2),
      BlockType.repeat || BlockType.forever => const Color(0xFF7C3AED),
      BlockType.ifSensor => const Color(0xFF1F8A5B),
      BlockType.drawing || BlockType.melody || BlockType.text => const Color(0xFFC0306A),
    };

bool usesMotors(List<Block> bs) => bs.any((b) =>
    b.type == BlockType.action ||
    b.type == BlockType.motorOn ||
    b.type == BlockType.turnDeg ||
    b.type == BlockType.driveCm ||
    b.type == BlockType.driveSync ||
    b.type == BlockType.motorDeg ||
    usesMotors(b.body) ||
    usesMotors(b.elseBody));

// ============================ רשימת התוכניות ============================

class BlocksHomeScreen extends StatefulWidget {
  const BlocksHomeScreen({super.key});
  @override
  State<BlocksHomeScreen> createState() => _BlocksHomeScreenState();
}

class _BlocksHomeScreenState extends State<BlocksHomeScreen> {
  late List<BlockProgram> programs = loadPrograms();
  final Set<BlockProgram> _sel = {};
  bool get _selecting => _sel.isNotEmpty;

  Future<void> _open(BlockProgram p) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => BlockEditorScreen(program: p, all: programs)));
    setState(() {});
  }

  Future<void> _new() async {
    final p = BlockProgram('תוכנית ${programs.length + 1}');
    programs.add(p);
    await savePrograms(programs);
    if (mounted) _open(p);
  }

  Future<void> _deleteSelected() async {
    final n = _sel.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(n == 1 ? 'למחוק את "${_sel.first.name}"?' : 'למחוק $n תוכניות?'),
        content: const Text('אי אפשר לבטל.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('מחיקה')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      programs.removeWhere(_sel.contains);
      _sel.clear();
    });
    await savePrograms(programs);
  }

  /// מעתיק שיעור מהקורס לתוכניות שלי (פעם אחת — לא כפילויות).
  Future<void> _copyLesson(CourseLesson l) async {
    final name = l.program().name;
    final exist = programs.where((p) => p.name == name).firstOrNull;
    if (exist != null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('התוכנית כבר אצלכם — פותחים אותה')));
      return _open(exist);
    }
    final p = l.program();
    programs.add(p);
    await savePrograms(programs);
    if (mounted) _open(p);
  }

  void _lessonSheet(CourseLesson l) {
    final prog = l.program();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('שיעור ${l.n} · ${l.level}', style: TextStyle(color: RK.muted)),
            Text(l.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(l.goal, style: const TextStyle(fontSize: 16, height: 1.4)),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: RK.navy2, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final line in _lines(prog.blocks, 0)) Text(line, style: const TextStyle(fontSize: 14, height: 1.5))]),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(c);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => BlockRunScreen(program: l.program(), onRobot: false)));
                  },
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('הרצה במסך'),
                ),
              ),
              const SizedBox(width: 8),
              if (app.m5.isConnected)
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF1F8A5B)),
                    onPressed: () {
                      Navigator.pop(c);
                      Navigator.push(context, MaterialPageRoute(builder: (_) => BlockRunScreen(program: l.program(), onRobot: true)));
                    },
                    icon: const Icon(Icons.smart_toy),
                    label: const Text('על הרובוט'),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(c);
                _copyLesson(l);
              },
              icon: const Icon(Icons.content_copy),
              label: const Text('להעתיק לתוכניות שלי ולשנות'),
            ),
          ]),
        ),
      ),
    );
  }

  static List<String> _lines(List<Block> bs, int depth) => [
        for (final b in bs) ...[
          '${'    ' * depth}${describe(b)}',
          ..._lines(b.body, depth + 1),
          if (b.elseBody.isNotEmpty) ...['${'    ' * depth}אחרת:', ..._lines(b.elseBody, depth + 1)],
        ]
      ];

  Widget _mine() => ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
        Text(
            app.current == null
                ? 'התוכניות נשמרות לכל תלמיד בנפרד.'
                : 'התוכניות של ${app.current!.name}. לחיצה ארוכה = סימון כמה תוכניות למחיקה.',
            style: TextStyle(color: RK.muted, fontSize: 15, height: 1.4)),
        const SizedBox(height: 10),
        if (programs.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(children: [
              const Text('🧩', style: TextStyle(fontSize: 48)),
              const SizedBox(height: 6),
              Text('עוד אין תוכניות. לוחצים "תוכנית חדשה" — או מתחילים מהקורס.', textAlign: TextAlign.center, style: TextStyle(color: RK.muted, fontSize: 16)),
            ]),
          ),
        for (final p in programs)
          Card(
            color: _sel.contains(p) ? RK.blue.withValues(alpha: 0.18) : null,
            child: ListTile(
              leading: _selecting
                  ? Checkbox(value: _sel.contains(p), onChanged: (v) => setState(() => v == true ? _sel.add(p) : _sel.remove(p)))
                  : const Icon(Icons.extension, color: Color(0xFF7C3AED)),
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${_count(p.blocks)} בלוקים'),
              onTap: () => _selecting ? setState(() => _sel.contains(p) ? _sel.remove(p) : _sel.add(p)) : _open(p),
              onLongPress: () => setState(() => _sel.add(p)),
              trailing: _selecting
                  ? null
                  : IconButton(
                      tooltip: 'מחיקה',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        _sel
                          ..clear()
                          ..add(p);
                        _deleteSelected();
                      },
                    ),
            ),
          ),
      ]);

  Widget _course() {
    final levels = <String>[];
    for (final l in course) {
      if (!levels.contains(l.level)) levels.add(l.level);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
      Text('30 תוכניות לדוגמה — מהצעד הראשון ועד רובוט שמקשיב ומרגיש. פותחים, מריצים, ומעתיקים כדי לשנות.',
          style: TextStyle(color: RK.muted, fontSize: 15, height: 1.4)),
      for (final lv in levels) ...[
        Padding(padding: const EdgeInsets.only(top: 14, bottom: 4), child: Text(lv, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
        for (final l in course.where((x) => x.level == lv))
          Card(
            child: ListTile(
              leading: CircleAvatar(backgroundColor: const Color(0xFF7C3AED), child: Text('${l.n}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              title: Text(l.title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(l.goal, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: programs.any((p) => p.name == l.program().name) ? const Icon(Icons.check_circle, color: Color(0xFF22C55E)) : const Icon(Icons.chevron_left),
              onTap: () => _lessonSheet(l),
            ),
          ),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_selecting ? 'נבחרו ${_sel.length}' : 'מתכנתים בבלוקים'),
          leading: _selecting ? IconButton(icon: const Icon(Icons.close), onPressed: () => setState(_sel.clear)) : null,
          actions: [
            if (_selecting) ...[
              TextButton(onPressed: () => setState(() => _sel.addAll(programs)), child: const Text('הכול')),
              IconButton(tooltip: 'מחיקת הנבחרות', icon: const Icon(Icons.delete), onPressed: _deleteSelected),
            ] else if (app.isAdmin)
              IconButton(
                tooltip: 'כל התוכניות (מנהל)',
                icon: const Icon(Icons.admin_panel_settings),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AllProgramsScreen())).then((_) => setState(() => programs = loadPrograms())),
              ),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'התוכניות שלי'), Tab(text: '🎓 קורס · 30 דוגמאות')]),
        ),
        floatingActionButton: _selecting ? null : FloatingActionButton.extended(onPressed: _new, icon: const Icon(Icons.add), label: const Text('תוכנית חדשה')),
        body: SafeArea(child: TabBarView(children: [_mine(), _course()])),
      ),
    );
  }

  static int _count(List<Block> bs) => bs.fold(0, (a, b) => a + 1 + _count(b.body) + _count(b.elseBody));
}

/// מנהל: התוכניות של כל התלמידים במכשיר — סימון ומחיקה (גם של כולם).
class AllProgramsScreen extends StatefulWidget {
  const AllProgramsScreen({super.key});
  @override
  State<AllProgramsScreen> createState() => _AllProgramsScreenState();
}

class _AllProgramsScreenState extends State<AllProgramsScreen> {
  final Set<String> _sel = {}; // "מפתח|אינדקס"

  Map<String, List<BlockProgram>> _load() {
    final prefs = app.pins.prefs;
    return {
      for (final k in prefs.getKeys().where((k) => k.startsWith('blocks_v1_')).toList()..sort())
        k: BlockProgram.decodeAll(prefs.getString(k)),
    }..removeWhere((_, v) => v.isEmpty);
  }

  String _owner(String key) {
    final id = key.substring('blocks_v1_'.length);
    if (id == 'guest') return 'אורח / מנהל';
    return app.pins.players.where((p) => p.id == id).firstOrNull?.name ?? 'תלמיד שנמחק';
  }

  Future<void> _delete({bool all = false}) async {
    final data = _load();
    final n = all ? data.values.fold<int>(0, (a, l) => a + l.length) : _sel.length;
    if (n == 0) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(all ? 'למחוק את כל $n התוכניות של כל התלמידים?' : 'למחוק $n תוכניות?'),
        content: const Text('אי אפשר לבטל.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: RK.red), onPressed: () => Navigator.pop(c, true), child: const Text('מחיקה')),
        ],
      ),
    );
    if (ok != true) return;
    final prefs = app.pins.prefs;
    for (final e in data.entries) {
      final keep = <BlockProgram>[
        for (final (i, p) in e.value.indexed)
          if (!all && !_sel.contains('${e.key}|$i')) p,
      ];
      await prefs.setString(e.key, BlockProgram.encodeAll(keep));
    }
    setState(_sel.clear);
  }

  @override
  Widget build(BuildContext context) {
    final data = _load();
    return Scaffold(
      appBar: AppBar(title: Text(_sel.isEmpty ? 'כל התוכניות (מנהל)' : 'נבחרו ${_sel.length}'), actions: [
        if (_sel.isNotEmpty) IconButton(tooltip: 'מחיקת הנבחרות', icon: const Icon(Icons.delete), onPressed: () => _delete()),
        PopupMenuButton<String>(
          onSelected: (v) => _delete(all: true),
          itemBuilder: (_) => const [PopupMenuItem(value: 'all', child: Text('מחיקת כל התוכניות של כולם'))],
        ),
      ]),
      body: SafeArea(
        child: data.isEmpty
            ? Center(child: Text('אין תוכניות במכשיר', style: TextStyle(color: RK.muted, fontSize: 18)))
            : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
                for (final e in data.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 12, bottom: 4),
                    child: Row(children: [
                      Expanded(child: Text('👤 ${_owner(e.key)} · ${e.value.length}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                      TextButton(
                        onPressed: () => setState(() {
                          for (var i = 0; i < e.value.length; i++) {
                            _sel.add('${e.key}|$i');
                          }
                        }),
                        child: const Text('סימון הכול'),
                      ),
                    ]),
                  ),
                  for (final (i, p) in e.value.indexed)
                    CheckboxListTile(
                      dense: true,
                      value: _sel.contains('${e.key}|$i'),
                      onChanged: (v) => setState(() => v == true ? _sel.add('${e.key}|$i') : _sel.remove('${e.key}|$i')),
                      title: Text(p.name),
                    ),
                ],
              ]),
      ),
    );
  }
}

// ============================ העורך ============================

class BlockEditorScreen extends StatefulWidget {
  final BlockProgram program;
  final List<BlockProgram> all;
  /// כשהתוכנית שייכת לכלל או לכרטיס — שומרים דרך הפונקציה הזו ולא ברשימת התוכניות.
  final VoidCallback? onChanged;
  const BlockEditorScreen({super.key, required this.program, required this.all, this.onChanged});
  @override
  State<BlockEditorScreen> createState() => _BlockEditorScreenState();
}

class _BlockEditorScreenState extends State<BlockEditorScreen> {
  BlockProgram get p => widget.program;

  void _save() {
    if (widget.onChanged != null) {
      widget.onChanged!();
    } else {
      savePrograms(widget.all);
    }
    setState(() {});
  }

  Future<void> _rename() async {
    final ctl = TextEditingController(text: p.name);
    final n = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('שם התוכנית'),
        content: TextField(controller: ctl, autofocus: true, maxLength: 24),
        actions: [FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('שמירה'))],
      ),
    );
    if (n != null && n.isNotEmpty) {
      p.name = n;
      _save();
    }
  }

  Future<void> _add(List<Block> into) async {
    final b = await showModalBottomSheet<Block>(context: context, showDragHandle: true, isScrollControlled: true, builder: (c) => const _Palette());
    if (b == null) return;
    into.add(b);
    _save();
    if (b.type != BlockType.action && b.type != BlockType.stop && b.type != BlockType.beep && b.type != BlockType.forever && b.type != BlockType.melody) {
      await _edit(b);
    }
  }

  Future<void> _edit(Block b) async {
    await showModalBottomSheet<void>(context: context, showDragHandle: true, isScrollControlled: true, builder: (c) => _BlockEditor(block: b));
    _save();
  }

  void _move(List<Block> list, int i, int d) {
    final j = i + d;
    if (j < 0 || j >= list.length) return;
    final x = list.removeAt(i);
    list.insert(j, x);
    _save();
  }

  // ---------- גרירה ----------
  bool _dragging = false;

  /// האם [list] נמצאת בתוך [b] (כדי שלא נגרור לולאה לתוך עצמה).
  bool _inside(Block b, List<Block> list) {
    if (identical(b.body, list) || identical(b.elseBody, list)) return true;
    return [...b.body, ...b.elseBody].any((c) => _inside(c, list));
  }

  Widget _drop(List<Block> into, int index, {bool emptyBody = false}) => DragTarget<_Drag>(
        onWillAcceptWithDetails: (d) => !identical(d.data.b, into) && !_inside(d.data.b, into),
        onAcceptWithDetails: (d) {
          final from = d.data.from;
          final old = from.indexOf(d.data.b);
          if (old < 0) return;
          var at = index;
          if (identical(from, into) && old < at) at--;
          from.removeAt(old);
          into.insert(at.clamp(0, into.length), d.data.b);
          _save();
        },
        builder: (context, cand, _) {
          final hot = cand.isNotEmpty;
          final h = hot ? 40.0 : (_dragging ? (emptyBody ? 34.0 : 14.0) : (emptyBody ? 0.0 : 4.0));
          return AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            height: h,
            margin: const EdgeInsets.symmetric(vertical: 1),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: hot ? RK.orange.withValues(alpha: 0.35) : (_dragging ? RK.blue.withValues(alpha: 0.10) : Colors.transparent),
              borderRadius: BorderRadius.circular(10),
              border: _dragging ? Border.all(color: hot ? RK.orange : RK.blue.withValues(alpha: 0.3)) : null,
            ),
            child: hot || (_dragging && emptyBody) ? Text(hot ? 'משחררים כאן' : 'גוררים לכאן', style: const TextStyle(fontSize: 13)) : null,
          );
        },
      );

  Widget _list(List<Block> list, int depth) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < list.length; i++) ...[_drop(list, i), _blockTile(list, i, depth)],
      _drop(list, list.length, emptyBody: list.isEmpty && depth > 0),
      Padding(
        padding: EdgeInsetsDirectional.only(start: depth == 0 ? 0 : 4, top: 2, bottom: 6),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => _add(list),
            icon: const Icon(Icons.add_circle_outline, size: 20),
            label: Text(depth == 0 ? 'הוספת בלוק' : 'הוספה בפנים'),
          ),
        ),
      ),
    ]);
  }

  Widget _blockTile(List<Block> list, int i, int depth) {
    final b = list[i];
    final color = blockColor(b.type);
    final tile = Material(
      color: color.withValues(alpha: RK.light ? 0.12 : 0.22),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _edit(b),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
          child: Row(children: [
            Container(width: 10, height: 34, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(5))),
            const SizedBox(width: 10),
            Expanded(child: Text(describe(b), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
            PopupMenuButton<String>(
              tooltip: 'פעולות',
              onSelected: (a) {
                switch (a) {
                  case 'up':
                    _move(list, i, -1);
                  case 'down':
                    _move(list, i, 1);
                  case 'copy':
                    list.insert(i + 1, b.copy());
                    _save();
                  case 'delete':
                    list.removeAt(i);
                    _save();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'up', child: Text('למעלה')),
                PopupMenuItem(value: 'down', child: Text('למטה')),
                PopupMenuItem(value: 'copy', child: Text('שכפול')),
                PopupMenuItem(value: 'delete', child: Text('מחיקה')),
              ],
            ),
          ]),
        ),
      ),
    );
    final draggable = LongPressDraggable<_Drag>(
      data: _Drag(list, b),
      hapticFeedbackOnStart: true,
      onDragStarted: () => setState(() => _dragging = true),
      onDragEnd: (_) => setState(() => _dragging = false),
      onDraggableCanceled: (_, __) => setState(() => _dragging = false),
      feedback: Material(
        elevation: 8,
        color: color,
        borderRadius: BorderRadius.circular(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 280),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(describe(b), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: tile),
      child: tile,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        draggable,
        if (b.isContainer)
          Container(
            margin: const EdgeInsetsDirectional.only(start: 18, top: 4),
            padding: const EdgeInsetsDirectional.only(start: 10),
            decoration: BoxDecoration(border: BorderDirectional(start: BorderSide(color: color, width: 3))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (b.type == BlockType.ifSensor) Text('אז:', style: TextStyle(color: RK.muted, fontWeight: FontWeight.w700)),
              _list(b.body, depth + 1),
              if (b.type == BlockType.ifSensor) ...[
                Text('אחרת:', style: TextStyle(color: RK.muted, fontWeight: FontWeight.w700)),
                _list(b.elseBody, depth + 1),
              ],
            ]),
          ),
      ]),
    );
  }

  void _showCode() {
    final code = BlockPython(app.m5.config).compile(p.blocks);
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('הקוד שנשלח לרובוט (Python)'),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: SelectableText(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('סגירה'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final connected = app.m5.isConnected;
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(onTap: _rename, child: Text(p.name)),
        actions: [
          IconButton(tooltip: 'שינוי שם', icon: const Icon(Icons.edit), onPressed: _rename),
          IconButton(tooltip: 'הקוד בפייתון', icon: const Icon(Icons.code), onPressed: _showCode),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 16), children: [
              if (p.blocks.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('✋ לחיצה ארוכה על בלוק וגרירה — כדי לשנות סדר או להכניס ללולאה / לתנאי',
                      style: TextStyle(color: RK.muted, fontSize: 13)),
                ),
              if (p.blocks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text('התוכנית ריקה. לחצו "הוספת בלוק" כדי להתחיל.', textAlign: TextAlign.center, style: TextStyle(color: RK.muted, fontSize: 16)),
                ),
              _list(p.blocks, 0),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: p.blocks.isEmpty ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => BlockRunScreen(program: p, onRobot: false))),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('הרצה במסך'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF08A00)),
                  onPressed: p.blocks.isEmpty || !connected
                      ? null
                      : () => Navigator.push(context, MaterialPageRoute(builder: (_) => BlockRunScreen(program: p, onRobot: true))),
                  icon: const Icon(Icons.smart_toy),
                  label: Text(connected ? 'הרצה ברובוט' : 'רובוט לא מחובר'),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ============================ לוח הבלוקים ============================

class _Palette extends StatelessWidget {
  const _Palette();

  @override
  Widget build(BuildContext context) {
    Widget group(String title, List<Block> blocks) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 10, bottom: 6), child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in blocks)
              ActionChip(
                backgroundColor: blockColor(b.type).withValues(alpha: 0.18),
                side: BorderSide(color: blockColor(b.type)),
                label: Text(describe(b)),
                onPressed: () => Navigator.pop(context, b),
              ),
          ]),
        ]);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
          group('תנועה', [
            for (final a in RobotAction.values.where((a) => a != RobotAction.beep)) Block(BlockType.action, action: a),
            Block(BlockType.motorOn, motor: RobotCommand.forward),
            Block(BlockType.motorOn, motor: RobotCommand.backward),
            Block(BlockType.turnDeg, motor: RobotCommand.turnRight, value: 90),
            Block(BlockType.turnDeg, motor: RobotCommand.turnLeft, value: 90),
            Block(BlockType.stop),
          ]),
          group('🎤 פקודות קוליות', [
            Block(BlockType.waitVoice, text: 'קדימה'),
            Block(BlockType.ifVoice, text: 'ימינה'),
            Block(BlockType.ifVoice, text: 'עצור'),
          ]),
          group('תנועה מדויקת (מקודדים)', [
            Block(BlockType.turnDeg, motor: RobotCommand.turnRight, value: 90),
            Block(BlockType.turnDeg, motor: RobotCommand.turnLeft, value: 90),
            Block(BlockType.turnDeg, motor: RobotCommand.turnRight, value: 45),
            Block(BlockType.turnDeg, motor: RobotCommand.turnLeft, value: 45),
            Block(BlockType.driveCm, motor: RobotCommand.forward, value: 30),
            Block(BlockType.driveCm, motor: RobotCommand.backward, value: 20),
            Block(BlockType.driveSync, motor: RobotCommand.forward, seconds: 2),
            Block(BlockType.motorDeg, times: 1, value: 180),
            Block(BlockType.motorDeg, times: 2, value: 360),
          ]),
          group('אור וצליל', [for (final c in [2, 1, 3, 4, 7, 0]) Block(BlockType.led, led: c), Block(BlockType.beep)]),
          group('לולאות והמתנה', [Block(BlockType.repeat), Block(BlockType.forever), Block(BlockType.wait)]),
          group('ציורים, טקסט ומנגינות', [
            Block(BlockType.text, text: 'שלום', showSeconds: 0.4),
            Block(BlockType.text, text: 'Hello', showSeconds: 0.4),
            for (final d in [...loadDrawingsForPalette(), ...app.shared.drawings, ...LedDrawing.presets].take(16)) Block(BlockType.drawing, drawing: d, showSeconds: 2),
            for (final m in [...loadMelodiesForPalette(), ...app.shared.melodies, ...Melody.presets].take(20)) Block(BlockType.melody, melody: m),
          ]),
          group('חיישנים', [
            Block(BlockType.ifSensor, sensor: SensorKind.distance, cmp: Cmp.less, value: 15),
            Block(BlockType.waitUntil, sensor: SensorKind.distance, cmp: Cmp.less, value: 15),
            Block(BlockType.ifSensor, sensor: SensorKind.touchLeft, value: 1),
            Block(BlockType.waitUntil, sensor: SensorKind.touchRight, value: 1),
            Block(BlockType.ifSensor, sensor: SensorKind.touchExt, value: 1),
            Block(BlockType.waitUntil, sensor: SensorKind.touchExt, value: 1),
            Block(BlockType.ifSensor, sensor: SensorKind.tiltX, cmp: Cmp.greater, value: 30),
            Block(BlockType.ifSensor, sensor: SensorKind.color, cmp: Cmp.equal, value: 1),
          ]),
        ]),
      ),
    );
  }
}

// ============================ עריכת בלוק ============================

class _BlockEditor extends StatefulWidget {
  final Block block;
  const _BlockEditor({required this.block});
  @override
  State<_BlockEditor> createState() => _BlockEditorState();
}

class _BlockEditorState extends State<_BlockEditor> {
  Block get b => widget.block;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Text(describe(b), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
    ];
    switch (b.type) {
      case BlockType.action:
        children.add(Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in RobotAction.values)
            ChoiceChip(label: Text('${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'), selected: b.action == a, onSelected: (_) => setState(() => b.action = a)),
        ]));
      case BlockType.motorOn:
        children.add(Wrap(spacing: 8, children: [
          for (final m in [RobotCommand.forward, RobotCommand.backward, RobotCommand.turnLeft, RobotCommand.turnRight])
            ChoiceChip(label: Text(motorNames[m]!), selected: b.motor == m, onSelected: (_) => setState(() => b.motor = m)),
        ]));
      case BlockType.turnDeg:
        children.addAll([
          SegmentedButton<RobotCommand>(
            segments: const [
              ButtonSegment(value: RobotCommand.turnLeft, label: Text('↰ שמאלה')),
              ButtonSegment(value: RobotCommand.turnRight, label: Text('↱ ימינה')),
            ],
            selected: {b.motor == RobotCommand.turnLeft ? RobotCommand.turnLeft : RobotCommand.turnRight},
            onSelectionChanged: (v) => setState(() => b.motor = v.first),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final d in [15, 30, 45, 90, 135, 180, 360])
              ChoiceChip(label: Text('$d°'), selected: b.value.round() == d, onSelected: (_) => setState(() => b.value = d.toDouble())),
          ]),
          Slider(min: 5, max: 360, divisions: 71, label: '${b.value.round()}°', value: b.value.clamp(5, 360).toDouble(), onChanged: (v) => setState(() => b.value = v.roundToDouble())),
          Text('ברובוט: לפי המקודדים, קוטר הגלגל ורוחב הרובוט שהוגדרו במסך החיבור', style: TextStyle(color: RK.muted, fontSize: 13)),
        ]);
      case BlockType.waitVoice:
      case BlockType.ifVoice:
        children.addAll([
          TextFormField(
            initialValue: b.text,
            maxLength: 30,
            decoration: const InputDecoration(labelText: 'מה אומרים? (מילה או משפט קצר)'),
            onChanged: (v) => setState(() => b.text = v.trim()),
          ),
          Wrap(spacing: 6, children: [
            for (final w in ['קדימה', 'אחורה', 'ימינה', 'שמאלה', 'עצור', 'רקוד', 'אדום', 'שלום'])
              ActionChip(label: Text(w), onPressed: () => setState(() => b.text = w)),
          ]),
          const SizedBox(height: 6),
          Text(
              b.type == BlockType.waitVoice
                  ? 'התוכנית מחכה עד שאומרים את המילה. הטלפון מקשיב — גם כשהתוכנית רצה על הרובוט.'
                  : 'אם אמרו את המילה מאז הבדיקה הקודמת — מבצעים את מה שבפנים. שמים בתוך "חזור לנצח" כדי להקשיב כל הזמן.',
              style: TextStyle(color: RK.muted, fontSize: 13)),
        ]);
      case BlockType.motorDeg:
        children.addAll([
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: RK.orange.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
            child: const Text('⚠️ עובד רק עם מנוע דגם BE-3581 (מנוע עם מקודד). במנוע אחר תופיע הודעה שאין מקודד.'),
          ),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            segments: const [ButtonSegment(value: 1, label: Text('מנוע M1')), ButtonSegment(value: 2, label: Text('מנוע M2'))],
            selected: {b.times == 2 ? 2 : 1},
            onSelectionChanged: (v) => setState(() => b.times = v.first),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final d in [45, 90, 180, 360, 720, -90, -180, -360])
              ChoiceChip(label: Text('$d°'), selected: b.value.round() == d, onSelected: (_) => setState(() => b.value = d.toDouble())),
          ]),
          Slider(min: -1080, max: 1080, divisions: 144, label: '${b.value.round()}°', value: b.value.clamp(-1080, 1080).toDouble(), onChanged: (v) => setState(() => b.value = v.roundToDouble())),
          Text('מספר שלילי = הכיוון ההפוך. המהירות לפי הסרגל (עד 60).', style: TextStyle(color: RK.muted, fontSize: 13)),
        ]);
      case BlockType.driveCm:
      case BlockType.driveSync:
        children.addAll([
          SegmentedButton<RobotCommand>(
            segments: const [ButtonSegment(value: RobotCommand.forward, label: Text('קדימה')), ButtonSegment(value: RobotCommand.backward, label: Text('אחורה'))],
            selected: {b.motor == RobotCommand.backward ? RobotCommand.backward : RobotCommand.forward},
            onSelectionChanged: (v) => setState(() => b.motor = v.first),
          ),
          if (b.type == BlockType.driveCm)
            Slider(min: 5, max: 200, divisions: 39, label: '${b.value.round()} ס״מ', value: b.value.clamp(5, 200).toDouble(), onChanged: (v) => setState(() => b.value = v.roundToDouble()))
          else
            Slider(min: 0.5, max: 10, divisions: 19, label: '${b.seconds} ש׳', value: b.seconds.clamp(0.5, 10).toDouble(), onChanged: (v) => setState(() => b.seconds = (v * 2).round() / 2)),
          Text('נסיעה ישרה: הבקר משווה בין שני הגלגלים ומתקן — גם כשאחד מהם חלש יותר', style: TextStyle(color: RK.muted, fontSize: 13)),
        ]);
      case BlockType.led:
        children.add(Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in M5Repl.ledPalette)
            ChoiceChip(
              avatar: CircleAvatar(backgroundColor: Color(c.argb)),
              label: Text(c.verified ? c.name : '${c.name}*'),
              selected: b.led == c.code,
              onSelected: (_) => setState(() => b.led = c.code),
            ),
        ]));
      case BlockType.wait:
        children.add(Slider(min: 0.2, max: 10, divisions: 49, label: b.seconds.toStringAsFixed(1), value: b.seconds.clamp(0.2, 10), onChanged: (v) => setState(() => b.seconds = (v * 10).round() / 10)));
      case BlockType.repeat:
        children.add(Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton.filledTonal(onPressed: () => setState(() => b.times = math.max(1, b.times - 1)), icon: const Icon(Icons.remove)),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: Text('${b.times}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800))),
          IconButton.filledTonal(onPressed: () => setState(() => b.times = math.min(100, b.times + 1)), icon: const Icon(Icons.add)),
        ]));
      case BlockType.ifSensor:
      case BlockType.waitUntil:
        children.addAll([
          const Text('חיישן:'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in SensorKind.values)
              ChoiceChip(
                label: Text(sensorNames[k]!),
                selected: b.sensor == k,
                onSelected: (_) => setState(() {
                  b.sensor = k;
                  b.value = isTouch(k) ? 1 : (k == SensorKind.distance ? 15 : (k == SensorKind.color ? 1 : 30));
                }),
              ),
          ]),
          const SizedBox(height: 10),
          if (isTouch(b.sensor))
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: true, label: Text('לחוץ')), ButtonSegment(value: false, label: Text('לא לחוץ'))],
              selected: {b.value > 0},
              onSelectionChanged: (v) => setState(() => b.value = v.first ? 1 : 0),
            )
          else ...[
            SegmentedButton<Cmp>(
              segments: [for (final c in Cmp.values) ButtonSegment(value: c, label: Text(cmpNames[c]!))],
              selected: {b.cmp},
              onSelectionChanged: (v) => setState(() => b.cmp = v.first),
            ),
            Slider(
              min: b.sensor == SensorKind.distance ? 0 : (b.sensor == SensorKind.color ? 0 : -90),
              max: b.sensor == SensorKind.distance ? 200 : (b.sensor == SensorKind.color ? 10 : 90),
              divisions: b.sensor == SensorKind.color ? 10 : 180,
              label: b.value.round().toString(),
              value: b.value.clamp(b.sensor == SensorKind.distance || b.sensor == SensorKind.color ? 0 : -90,
                  b.sensor == SensorKind.distance ? 200 : (b.sensor == SensorKind.color ? 10 : 90)).toDouble(),
              onChanged: (v) => setState(() => b.value = v.roundToDouble()),
            ),
            Text(b.sensor == SensorKind.distance ? 'בסנטימטרים' : (b.sensor == SensorKind.color ? 'קוד הצבע שהחיישן מחזיר' : 'מעלות בקירוב'),
                style: TextStyle(color: RK.muted, fontSize: 13)),
          ],
        ]);
      case BlockType.text:
        children.addAll([
          TextFormField(
            initialValue: b.text,
            maxLength: HebrewDisplay.maxChars,
            decoration: const InputDecoration(labelText: 'מה לכתוב על מסך הבקר? (עברית או אנגלית)'),
            onChanged: (v) => setState(() => b.text = v),
          ),
          if (HebrewDisplay.hasHebrew(b.text) && HebrewDisplay.validate(b.text) != null)
            Text(HebrewDisplay.validate(b.text)!, style: const TextStyle(color: Color(0xFFFF8A95))),
          if (HebrewDisplay.hasHebrew(b.text)) ...[
            SegmentedButton<bool>(
              segments: const [ButtonSegment(value: false, label: Text('אות אחר אות')), ButtonSegment(value: true, label: Text('מילה נעה'))],
              selected: {b.scrolling},
              onSelectionChanged: (v) => setState(() {
                b.scrolling = v.first;
                b.showSeconds = v.first ? 0.1 : 0.4;
              }),
            ),
            Text(b.scrolling ? 'שניות לכל צעד' : 'שניות לכל אות'),
            Slider(min: 0.05, max: 2, divisions: 39, label: b.showSeconds.toStringAsFixed(2), value: b.showSeconds.clamp(0.05, 2), onChanged: (v) => setState(() => b.showSeconds = double.parse(v.toStringAsFixed(2)))),
          ] else
            Text('טקסט באנגלית נכתב על המסך בפקודה של הבקר עצמו.', style: TextStyle(color: RK.muted, fontSize: 13)),
        ]);
      case BlockType.drawing:
        children.addAll([
          const Text('כמה זמן להציג את הציור?'),
          Slider(min: 0.5, max: 20, divisions: 39, label: '${b.showSeconds}', value: b.showSeconds.clamp(0.5, 20), onChanged: (v) => setState(() => b.showSeconds = (v * 2).round() / 2)),
        ]);
      default:
        children.add(Text('לבלוק הזה אין הגדרות.', style: TextStyle(color: RK.muted)));
    }
    children.add(Padding(
      padding: const EdgeInsets.only(top: 16),
      child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('סיום')),
    ));
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
      ),
    );
  }
}

// ============================ הרצה ============================

class BlockRunScreen extends StatefulWidget {
  final BlockProgram program;
  final bool onRobot;
  const BlockRunScreen({super.key, required this.program, required this.onRobot});
  @override
  State<BlockRunScreen> createState() => _BlockRunScreenState();
}

class _BlockRunScreenState extends State<BlockRunScreen> implements BlockHost {
  final robot = VirtualRobot();

  // עט: מסמן את המסלול של הרובוט במסך בצבע שבוחרים (null = עט מורם)
  Color? _pen = const Color(0xFFE11D48);
  final List<_Stroke> _trail = [];
  static const _penColors = [Color(0xFFE11D48), Color(0xFF2563EB), Color(0xFF16A34A), Color(0xFFF59E0B), Color(0xFF7C3AED), Color(0xFF111827)];

  void _penTick() {
    final c = _pen;
    if (c == null) return;
    final p = Offset(robot.x, robot.y);
    final last = _trail.isEmpty ? null : _trail.last;
    if (last == null || last.color != c) {
      _trail.add(_Stroke(c, [p]));
    } else if ((last.pts.last - p).distance > 0.002) {
      last.pts.add(p);
    }
  }

  void _setPen(Color? c) => setState(() {
        _pen = c;
        if (c != null) _trail.add(_Stroke(c, [Offset(robot.x, robot.y)]));
      });
  Timer? _loop;
  DateTime _last = DateTime.now();
  BlockRunner? _runner;
  Block? _current;
  String _status = '';
  bool _running = false;
  int _led = 0;
  String? _toast;
  LedDrawing? _shownDrawing;
  // חיישנים מדומים
  double _tiltX = 0, _tiltY = 0, _color = 0;
  bool _touchL = false, _touchR = false;
  // 🎤 פקודות קוליות בתוכנית: הטלפון מקשיב
  VoiceListener? _voice;
  bool _micOn = false;
  final List<String> _heardLog = [];
  String _lastHeard = '';
  // תוכנית עם קול + רובוט אמיתי: רצה מהטלפון ושולחת כל בלוק לרובוט
  bool get _hybrid => widget.onRobot && usesVoice(widget.program.blocks);
  Timer? _keepMotor;
  (double, double)? _motorLR;

  @override
  Future<bool> heard(String phrase) async {
    final p = VoiceParser.normalize(phrase);
    if (p.isEmpty) return false;
    final i = _heardLog.indexWhere((t) => t.contains(p));
    if (i < 0) return false;
    _heardLog.removeRange(0, i + 1);
    return true;
  }

  Future<void> _startVoice() async {
    final s = app.voice;
    final v = VoiceListener()
      ..lang = s.lang
      ..continuous = true
      ..onStatus = (st) {
        if (!mounted) return;
        setState(() => _micOn = st == 'listening' ? true : (st == 'off' ? false : _micOn));
      }
      ..onHeard = (t, fin) {
        if (!fin || t.trim().isEmpty) return;
        _heardLog.add(VoiceParser.normalize(t));
        if (_heardLog.length > 10) _heardLog.removeAt(0);
        if (mounted) setState(() => _lastHeard = t);
      };
    _voice = v;
    final err = await v.start();
    if (err != null && mounted) setState(() => _status = err);
  }

  void _stopVoice() {
    _voice?.stop();
    _voice = null;
  }

  // ---- הרצה היברידית: בלוק → רובוט ----
  void _robotMotor((double, double)? lr) {
    _keepMotor?.cancel();
    _motorLR = lr;
    if (lr == null) {
      app.m5.fastStop().catchError((_) {});
      return;
    }
    app.m5.fastTank(lr.$1, lr.$2).catchError((_) {});
    _keepMotor = Timer.periodic(const Duration(milliseconds: 1000), (_) {
      final m = _motorLR;
      if (m != null) app.m5.fastTank(m.$1, m.$2).catchError((_) {});
    });
  }

  Future<void> _robotAction(Block b) async {
    switch (b.type) {
      case BlockType.stop:
        _robotMotor(null);
      case BlockType.motorOn:
        _robotMotor(switch (b.motor) {
          RobotCommand.forward => (1.0, 1.0),
          RobotCommand.backward => (-1.0, -1.0),
          RobotCommand.turnLeft => (-1.0, 1.0),
          RobotCommand.turnRight => (1.0, -1.0),
          RobotCommand.stop => null,
        });
      default:
        _robotMotor(null);
        await app.m5.runAndWait(BlockPython(app.m5.config).compile([b]));
    }
  }

  @override
  void initState() {
    super.initState();
    _loop = Timer.periodic(const Duration(milliseconds: 33), (_) {
      final now = DateTime.now();
      robot.step(now.difference(_last), now: now);
      _last = now;
      _penTick();
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _runner?.cancel();
    _stopVoice();
    _keepMotor?.cancel();
    _loop?.cancel();
    if (widget.onRobot) app.m5.stop().catchError((_) {});
    super.dispose();
  }

  /// מרחק מדומה: מהרובוט עד הקיר שלפניו (הזירה = 100×100 ס״מ).
  double get simDistance {
    final h = robot.heading;
    final dx = math.sin(h), dy = -math.cos(h);
    var t = double.infinity;
    if (dx > 1e-6) t = math.min(t, (0.95 - robot.x) / dx);
    if (dx < -1e-6) t = math.min(t, (0.05 - robot.x) / dx);
    if (dy > 1e-6) t = math.min(t, (0.95 - robot.y) / dy);
    if (dy < -1e-6) t = math.min(t, (0.05 - robot.y) / dy);
    return (t * 100).clamp(0, 140).toDouble();
  }

  Future<void> _start() async {
    if (widget.onRobot && !usesVoice(widget.program.blocks)) {
      if (usesMotors(widget.program.blocks) && !app.m5.motionEnabled) {
        setState(() => _status = 'כדי שהרובוט ייסע — הפעילו "הרובוט האמיתי זז" במסך החיבור.');
        return;
      }
      setState(() {
        _running = true;
        _status = 'התוכנית נשלחה לרובוט ורצה עליו (עד דקה).';
      });
      try {
        await app.m5.runProgram(BlockPython(app.m5.config).compile(widget.program.blocks));
      } catch (e) {
        setState(() => _status = 'שגיאה: $e');
      }
      return;
    }
    robot.reset();
    final r = BlockRunner(this);
    setState(() {
      _runner = r;
      _running = true;
      _status = usesVoice(widget.program.blocks) ? '🎤 רץ ומקשיב…' : 'רץ…';
    });
    if (usesVoice(widget.program.blocks)) await _startVoice();
    await r.run(widget.program.blocks);
    _stopVoice();
    if (_hybrid) _robotMotor(null);
    if (!mounted) return;
    setState(() {
      _running = false;
      _current = null;
      _status = r.stoppedBecause ?? 'התוכנית הסתיימה ✓';
    });
  }

  void _stop() {
    TonePlayer.stop();
    _stopVoice();
    _keepMotor?.cancel();
    _runner?.cancel();
    robot.stop();
    if (widget.onRobot) app.m5.stop().catchError((_) {});
    setState(() {
      _running = false;
      _status = 'נעצר';
    });
  }

  // ---- BlockHost (הרצה במסך) ----
  @override
  void onBlock(Block b) {
    if (mounted) setState(() => _current = b);
  }

  @override
  Future<void> delay(Duration d) => Future<void>.delayed(d);

  @override
  Future<void> led(int code) async {
    if (_hybrid) app.m5.fastLed(code).catchError((_) {});
    _led = code;
    final c = M5Repl.ledPalette.where((x) => x.code == code).firstOrNull;
    robot.lightColor = code == 0 ? 0xFF3A3F4B : (c?.argb ?? 0xFFFFFFFF);
  }

  @override
  Future<void> action(Block b) async {
    if (_hybrid) {
      try {
        await _robotAction(b);
      } catch (e) {
        if (mounted) setState(() => _status = 'הרובוט: $e');
      }
      return;
    }
    switch (b.type) {
      case BlockType.stop:
        robot.stop();
      case BlockType.beep:
        _flash('🔔 ביפ!');
        await delay(const Duration(milliseconds: 300));
      case BlockType.motorOn:
        const long = Duration(seconds: 60);
        switch (b.motor) {
          case RobotCommand.forward:
            robot.drive(0.8, maxDuration: long);
          case RobotCommand.backward:
            robot.drive(-0.8, maxDuration: long);
          case RobotCommand.turnLeft:
            robot.turn(-1, maxDuration: long);
          case RobotCommand.turnRight:
            robot.turn(1, maxDuration: long);
          case RobotCommand.stop:
            robot.stop();
        }
      case BlockType.action when blockTurns.containsKey(b.action):
        final deg = blockTurns[b.action]!;
        final d = Duration(milliseconds: (deg.abs() * math.pi / 180 / 2.2 * 1000).round());
        robot.turn(deg < 0 ? -1 : 1, maxDuration: d);
        await delay(d);
        robot.stop();
      case BlockType.turnDeg:
        final d = Duration(milliseconds: (b.value.abs() * math.pi / 180 / 2.2 * 1000).round());
        robot.turn(b.motor == RobotCommand.turnLeft ? -1 : 1, maxDuration: d);
        await delay(d);
        robot.stop();
      case BlockType.motorDeg:
        _flash('⚙️ M${b.times == 2 ? 2 : 1} ${b.value.round()}°');
        await delay(Duration(milliseconds: (b.value.abs() / 360 * 1000).round().clamp(300, 4000)));
      case BlockType.driveCm:
        final d = Duration(milliseconds: (b.value.abs() * 50).round());
        robot.drive(b.motor == RobotCommand.backward ? -0.8 : 0.8, maxDuration: d);
        await delay(d);
        robot.stop();
      case BlockType.driveSync:
        final d = Duration(milliseconds: (b.seconds * 1000).round());
        robot.drive(b.motor == RobotCommand.backward ? -0.8 : 0.8, maxDuration: d);
        await delay(d);
        robot.stop();
      case BlockType.action when nonStopActions.containsKey(b.action):
        robot.drive(nonStopActions[b.action] == RobotCommand.forward ? 0.8 : -0.8, maxDuration: const Duration(minutes: 2));
      case BlockType.action:
        if (b.action == RobotAction.beep) _flash('🔔 ביפ!');
        for (final st in actionInfo[b.action]!.carSteps) {
          final d = Duration(milliseconds: st.ms);
          switch (st.cmd) {
            case RobotCommand.forward:
              robot.drive(st.speed, maxDuration: d);
            case RobotCommand.backward:
              robot.drive(-st.speed, maxDuration: d);
            case RobotCommand.turnLeft:
              robot.turn(-st.speed, maxDuration: d);
            case RobotCommand.turnRight:
              robot.turn(st.speed, maxDuration: d);
            case RobotCommand.stop:
              robot.stop();
          }
          await delay(d);
        }
        robot.stop();
      default:
        break;
    }
  }

  @override
  Future<void> drawing(LedDrawing d, double seconds) async {
    if (_hybrid) app.m5.runProgram('import rcu\n${d.python(seconds)}\n').catchError((_) {});
    setState(() => _shownDrawing = d);
    await delay(Duration(milliseconds: (seconds * 1000).round()));
    if (mounted) setState(() => _shownDrawing = null);
  }

  @override
  Future<void> text(String t, bool scrolling, double seconds) async {
    if (_hybrid) app.m5.showText(t, scrolling: scrolling, seconds: seconds).catchError((_) {});
    if (!HebrewDisplay.hasHebrew(t) || HebrewDisplay.validate(t) != null) {
      _flash('🔤 $t');
      await delay(const Duration(seconds: 1));
      return;
    }
    final frames = scrolling ? HebrewDisplay.scroll(t) : HebrewDisplay.letters(t);
    for (final f in frames) {
      if (!mounted) return;
      setState(() => _shownDrawing = LedDrawing('t', f));
      await delay(Duration(milliseconds: (seconds * 1000).round()));
    }
    if (mounted) setState(() => _shownDrawing = null);
  }

  @override
  Future<void> melody(Melody m) async {
    if (_hybrid) app.m5.playMelody(m.pythonLines()).catchError((_) {});
    try {
      await TonePlayer.play(m);
    } catch (_) {}
    await delay(Duration(milliseconds: (m.totalSeconds * 1000).round()));
  }

  @override
  Future<double?> sensor(SensorKind k) async {
    if (_hybrid) {
      try {
        final m = await app.m5.readSensors();
        return m[switch (k) {
          SensorKind.distance => 'dist',
          SensorKind.tiltX => 'tilt0',
          SensorKind.tiltY => 'tilt1',
          SensorKind.color => 'color',
          SensorKind.touchLeft => 'btnL',
          SensorKind.touchRight => 'btnR',
          SensorKind.touchExt => 'touch',
        }];
      } catch (_) {
        return null;
      }
    }
    return _simSensor(k);
  }

  double? _simSensor(SensorKind k) => switch (k) {
        SensorKind.distance => simDistance,
        SensorKind.tiltX => _tiltX,
        SensorKind.tiltY => _tiltY,
        SensorKind.color => _color,
        SensorKind.touchLeft => _touchL ? 1 : 0,
        SensorKind.touchRight => _touchR ? 1 : 0,
        SensorKind.touchExt => (_touchL || _touchR) ? 1 : 0, // במסך: כל אחד מכפתורי המגע
      };

  void _flash(String t) {
    setState(() => _toast = t);
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.onRobot ? 'הרצה ברובוט' : 'הרצה במסך')),
      body: SafeArea(
        child: Column(children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: RK.navy2, borderRadius: BorderRadius.circular(14)),
            child: Text(
                '${_current != null ? 'עכשיו: ${describe(_current!)}' : _status}${_voice != null ? '\n${_micOn ? '🎤 המיקרופון פתוח' : '🎙️ פותחים מיקרופון…'} · שמעתי: ${_lastHeard.isEmpty ? '…' : '"$_lastHeard"'}' : ''}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          if (!widget.onRobot) ...[
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(12),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: RK.cream, borderRadius: BorderRadius.circular(22)),
                child: Stack(children: [
                  Positioned.fill(child: CustomPaint(painter: _SimPainter(robot, _led, _trail))),
                  // בחירת צבע העט / עט מורם / ניקוי המסלול
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.85), borderRadius: BorderRadius.circular(14)),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: [
                          const Text('✏️', style: TextStyle(fontSize: 20)),
                          for (final c in _penColors)
                            GestureDetector(
                              onTap: () => _setPen(c),
                              child: Container(
                                margin: const EdgeInsets.symmetric(horizontal: 4),
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: c,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: _pen == c ? Colors.black : Colors.white, width: _pen == c ? 3 : 2),
                                ),
                              ),
                            ),
                          IconButton(
                            tooltip: 'להרים את העט',
                            onPressed: () => _setPen(null),
                            icon: Icon(Icons.edit_off, color: _pen == null ? Colors.black : Colors.black45),
                          ),
                          IconButton(
                            tooltip: 'ניקוי המסלול',
                            onPressed: () => setState(_trail.clear),
                            icon: const Icon(Icons.cleaning_services, color: Colors.black54),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(color: RK.nightFixed.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(10)),
                      child: Text('מרחק: ${simDistance.round()} ס״מ', style: const TextStyle(color: Colors.white)),
                    ),
                  ),
                  if (_shownDrawing != null)
                    Positioned(right: 10, top: 10, child: _MiniLed(_shownDrawing!)),
                  if (_toast != null)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: RK.nightFixed, borderRadius: BorderRadius.circular(14)),
                        child: Text(_toast!, style: const TextStyle(color: Colors.white, fontSize: 22)),
                      ),
                    ),
                ]),
              ),
            ),
            // חיישנים מדומים
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(children: [
                Row(children: [
                  const SizedBox(width: 64, child: Text('הטיה X')),
                  Expanded(child: Slider(min: -90, max: 90, value: _tiltX, onChanged: (v) => setState(() => _tiltX = v))),
                  SizedBox(width: 36, child: Text('${_tiltX.round()}')),
                ]),
                Row(children: [
                  const SizedBox(width: 64, child: Text('צבע')),
                  Expanded(child: Slider(min: 0, max: 10, divisions: 10, value: _color, onChanged: (v) => setState(() => _color = v))),
                  SizedBox(width: 36, child: Text('${_color.round()}')),
                ]),
                Row(children: [
                  Expanded(
                    child: GestureDetector(
                      onTapDown: (_) => setState(() => _touchL = true),
                      onTapUp: (_) => setState(() => _touchL = false),
                      onTapCancel: () => setState(() => _touchL = false),
                      child: _TouchPad('מגע שמאל', _touchL),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: GestureDetector(
                      onTapDown: (_) => setState(() => _touchR = true),
                      onTapUp: (_) => setState(() => _touchR = false),
                      onTapCancel: () => setState(() => _touchR = false),
                      child: _TouchPad('מגע ימין', _touchR),
                    ),
                  ),
                ]),
              ]),
            ),
          ] else
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text('הרובוט מריץ את התוכנית בעצמו, וקורא את החיישנים שלו.\nהכפתור האדום עוצר מיד.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 17, color: RK.muted, height: 1.5)),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: RK.red, minimumSize: const Size.fromHeight(60)),
                  onPressed: _stop,
                  icon: const Icon(Icons.stop),
                  label: const Text('עצור!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
                  onPressed: _running ? null : _start,
                  icon: const Icon(Icons.replay),
                  label: const Text('שוב'),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _MiniLed extends StatelessWidget {
  final LedDrawing d;
  const _MiniLed(this.d);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: const Color(0xFF29194C), borderRadius: BorderRadius.circular(10)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (var y = 0; y < 5; y++)
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var x = 0; x < 7; x++)
                  Container(
                    width: 11,
                    height: 11,
                    margin: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(color: d.at(x, y) ? Colors.white : const Color(0xFF604298), borderRadius: BorderRadius.circular(2)),
                  ),
              ]),
          ]),
        ),
      );
}

class _TouchPad extends StatelessWidget {
  final String label;
  final bool on;
  const _TouchPad(this.label, this.on);
  @override
  Widget build(BuildContext context) => Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: on ? const Color(0xFF1F8A5B) : RK.navy2, borderRadius: BorderRadius.circular(14)),
        child: Text(on ? '$label · לחוץ' : '$label (החזיקו)', style: TextStyle(color: on ? Colors.white : RK.text, fontWeight: FontWeight.w600)),
      );
}

/// קו אחד של העט: צבע ונקודות (במידות יחסיות 0..1 של המגרש).
class _Stroke {
  final Color color;
  final List<Offset> pts;
  _Stroke(this.color, this.pts);
}

class _SimPainter extends CustomPainter {
  final VirtualRobot robot;
  final int led;
  final List<_Stroke> trail;
  _SimPainter(this.robot, this.led, [this.trail = const []]);

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()..color = const Color(0xFFE3D6C3);
    for (var x = 12.0; x < size.width; x += 22) {
      for (var y = 12.0; y < size.height; y += 22) {
        canvas.drawCircle(Offset(x, y), 1.5, grid);
      }
    }
    final wall = Paint()
      ..color = const Color(0xFF8A6D4B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawRect(Rect.fromLTWH(size.width * 0.05, size.height * 0.05, size.width * 0.9, size.height * 0.9), wall);
    // המסלול שהעט סימן
    for (final st in trail) {
      if (st.pts.length < 2) continue;
      final path = Path()..moveTo(st.pts.first.dx * size.width, st.pts.first.dy * size.height);
      for (final p in st.pts.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      canvas.drawPath(
          path,
          Paint()
            ..color = st.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
    }
    canvas.save();
    canvas.translate(robot.x * size.width, robot.y * size.height);
    canvas.rotate(robot.heading);
    final wheel = Paint()..color = RK.navyFixed;
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-28, -12, 8, 24), const Radius.circular(3)), wheel);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(20, -12, 8, 24), const Radius.circular(3)), wheel);
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-22, -20, 44, 40), const Radius.circular(12)), Paint()..color = RK.blueFixed);
    // הנורה של הרובוט
    canvas.drawCircle(const Offset(0, 4), 8, Paint()..color = Color(robot.lightColor));
    canvas.drawPath(
        Path()
          ..moveTo(-6, -26)
          ..lineTo(6, -26)
          ..lineTo(0, -34)
          ..close(),
        Paint()..color = RK.orange);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SimPainter old) => true;
}


/// מה נגרר: הבלוק והרשימה שממנה הוא בא.
class _Drag {
  final List<Block> from;
  final Block b;
  const _Drag(this.from, this.b);
}
