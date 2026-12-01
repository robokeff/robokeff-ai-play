import 'dart:async';
import 'package:flutter/material.dart';

import '../blocks/blocks.dart';
import '../blocks/python.dart';
import '../game_engine/actions.dart';
import '../media/melody.dart';
import '../main.dart';
import '../diagnostics/error_journal.dart';
import '../robot_transport/robot_controller.dart';
import '../voice/voice_commands.dart';
import '../voice/voice_listener.dart';
import 'theme.dart';

/// הסבר על פקודות קוליות, בדיקה, והגדרות מתקדמות.
class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});
  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen> {
  late VoiceSettings s = app.voice;
  final _listener = VoiceListener();
  String _heard = '';
  String _result = '';
  String _status = '';
  String _robot = ''; // מה קרה ברובוט — לא נמחק כשההקשבה מתחדשת
  bool _robotBad = false;
  void _setRobot(String t, {bool bad = false}) {
    if (!mounted) return;
    setState(() {
      _robot = t;
      _robotBad = bad;
    });
    if (bad) ErrorJournal.record('קול → רובוט: $t', category: 'voice');
  }
  bool _onRobot = true; // לבדוק את הפקודות על רובוט M5 (כשמחובר)
  String? _lastRun;

  /// מבצע את הפקודה ברובוט M5 (כתוכנית קצרה שרצה בבקר).
  Future<void> _runOnM5(VoiceCommand c) async {
    if (!app.m5.isConnected) return _setRobot('הרובוט לא מחובר — הפקודה רק במסך', bad: true);
    final key = '${c.label}|${c.heard}';
    if (key == _lastRun) return;
    _lastRun = key;
    Future.delayed(const Duration(seconds: 2), () => _lastRun = null);
    try {
      if (c.kind == VoiceKind.stop) {
        await app.m5.stop();
        return;
      }
      final blocks = switch (c.kind) {
        VoiceKind.action => nonStopActions.containsKey(c.action)
            ? [Block(BlockType.action, action: c.action!), Block(BlockType.wait, seconds: 10)]
            : [for (var i = 0; i < c.times; i++) Block(BlockType.action, action: c.action!)],
        VoiceKind.sequence => [for (final a in c.actions) Block(BlockType.action, action: a)],
        VoiceKind.led => [Block(BlockType.led, led: c.led)],
        VoiceKind.melody => [Block(BlockType.melody, melody: Melody.presets.first)],
        VoiceKind.text => [Block(BlockType.text, text: c.text)],
        VoiceKind.stop => <Block>[],
      };
      _setRobot('🤖 שולחים לרובוט: ${c.label}…');
      final t0 = DateTime.now();
      await app.m5.runAndWait(BlockPython(app.m5.config).compile(blocks), timeout: const Duration(seconds: 25));
      _setRobot('🤖 בוצע ברובוט ✓ ${c.label} (${DateTime.now().difference(t0).inMilliseconds}ms)');
    } on PendingHardwareVerification {
      _setRobot('הרובוט מחובר אבל "הרובוט האמיתי זז" כבוי — מדליקים במסך החיבור', bad: true);
    } on TimeoutException {
      _setRobot('הבקר לא ענה בזמן (${c.label}). בודקים חיבור ומנסים שוב.', bad: true);
    } catch (e) {
      _setRobot('הרובוט לא ביצע: ${e.toString().replaceFirst('Exception: ', '')}', bad: true);
    }
  }

  Future<void> _editCustom([CustomVoiceCommand? cur]) async {
    final ctl = TextEditingController(text: cur?.phrase ?? '');
    var list = [...?cur?.actions];
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('פקודה קולית משלכם', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                TextField(controller: ctl, maxLength: 30, decoration: const InputDecoration(labelText: 'מה אומרים?', hintText: 'למשל: מסיבה, תעשה ריבוע, בוקר טוב')),
                const Text('ומה הרובוט עושה (לפי הסדר, עד 8):', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final (i, a) in list.indexed)
                    InputChip(label: Text('${i + 1}. ${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'), onDeleted: () => setSheet(() => list.removeAt(i))),
                ]),
                const Divider(height: 20),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final a in RobotAction.values)
                    ActionChip(label: Text('${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'), onPressed: list.length >= 8 ? null : () => setSheet(() => list.add(a))),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('שמירה'))),
                  if (cur != null) ...[
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () {
                        list = [];
                        Navigator.pop(ctx, true);
                      },
                      child: const Text('מחיקה'),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    if (cur != null) s.custom.remove(cur);
    final phrase = ctl.text.trim();
    if (phrase.isNotEmpty && list.isNotEmpty) s.custom.add(CustomVoiceCommand(phrase, list));
    await _save();
  }

  Future<void> _save() async {
    await app.setVoice(s);
    setState(() {});
  }

  @override
  void dispose() {
    _listener.stop();
    super.dispose();
  }

  Future<void> _toggleTest() async {
    if (_listener.active) {
      await _listener.stop();
      setState(() => _status = '');
      return;
    }
    _listener
      ..lang = s.lang
      ..continuous = true
      ..onStatus = (st) {
        if (mounted) setState(() => _status = st == 'listening' ? 'מקשיב… 🎤' : (st.startsWith('error') ? 'לא שמעתי, נסו שוב' : ''));
      }
      ..onHeard = (t, fin) {
        final c = VoiceParser.parse(t, s);
        if (c != null && _onRobot && (fin || c.kind == VoiceKind.stop)) _runOnM5(c);
        if (mounted) {
          setState(() {
            _heard = t;
            _result = c == null ? (fin ? 'לא הבנתי פקודה' : '') : 'הפקודה: ${c.label}';
          });
        }
      };
    final err = await _listener.start();
    if (err != null && mounted) setState(() => _status = err);
  }

  Future<void> _editWords(RobotAction a) async {
    final ctl = TextEditingController(text: (s.extra[a.name] ?? []).join(', '));
    final r = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('מילים משלכם ל"${actionInfo[a]!.name}"'),
        content: TextField(controller: ctl, autofocus: true, decoration: const InputDecoration(hintText: 'למשל: טוס, יאללה, זוז', helperText: 'מפרידים בפסיק')),
        actions: [FilledButton(onPressed: () => Navigator.pop(c, ctl.text), child: const Text('שמירה'))],
      ),
    );
    if (r == null) return;
    final words = r.split(RegExp('[,،]')).map((w) => w.trim()).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) {
      s.extra.remove(a.name);
    } else {
      s.extra[a.name] = words;
    }
    await _save();
  }

  Widget _cmd(String say, String does) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 150, child: Text('"$say"', style: const TextStyle(fontWeight: FontWeight.w700))),
          Expanded(child: Text(does, style: TextStyle(color: RK.muted))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('פקודות קוליות')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Text('מדברים אל הרובוט והוא מבצע! במסך המשחק לוחצים על 🎤 למעלה. הזיהוי משתמש בשירות הדיבור של הטלפון.',
              style: TextStyle(fontSize: 16, color: RK.muted, height: 1.4)),
          const SizedBox(height: 14),
          // ---------- בדיקה ----------
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: _listener.active ? RK.red : RK.blue),
                  onPressed: _toggleTest,
                  icon: Icon(_listener.active ? Icons.mic_off : Icons.mic),
                  label: Text(_listener.active ? 'הפסקת הבדיקה' : 'בדיקה: דברו ואראה מה הבנתי'),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('לבצע גם ברובוט M5'),
                  subtitle: Text(app.m5.isConnected ? 'הרובוט מחובר — כל פקודה שתובן תתבצע בו' : 'הרובוט לא מחובר. מתחברים במסך "רובוט M5 אמיתי"',
                      style: TextStyle(fontSize: 13, color: RK.muted)),
                  value: _onRobot && app.m5.isConnected,
                  onChanged: app.m5.isConnected ? (v) => setState(() => _onRobot = v) : null,
                ),
                if (_status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_status, textAlign: TextAlign.center)),
                if (_robot.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (_robotBad ? RK.red : const Color(0xFF1F8A5B)).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(_robot, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                if (_heard.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text('שמעתי: "$_heard"', textAlign: TextAlign.center)),
                if (_result.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_result, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          // ---------- הסבר ----------
          const Text('מה אפשר להגיד', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _cmd('קדימה / סע', 'נוסע קדימה'),
                _cmd('אחורה / רוורס', 'נוסע אחורה'),
                _cmd('ימינה / שמאלה', 'פונה'),
                _cmd('עצור / די', 'עוצר מיד (תמיד עובד)'),
                _cmd('רקוד, סובב, קפוץ', 'ריקוד, סיבוב, קפיצה'),
                _cmd('נופף / שלום, הנהן', 'מנופף, מהנהן'),
                _cmd('צפצף', 'צפצוף'),
                _cmd('אדום / ירוק / כחול…', 'מחליף צבע נורה (גם תכלת, סגול, לבן)'),
                _cmd('כבה', 'מכבה את הנורה'),
                _cmd('נגן מנגינה', 'מנגינה בטלפון וברובוט'),
                _cmd('כתוב שלום', 'כותב על מסך הבקר (עברית או אנגלית)'),
                _cmd('קדימה 3 פעמים', 'חוזר על הפעולה (עד 10)'),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Text('טיפים: מדברים ברור וקרוב לטלפון. בכיתה רועשת כדאי להפעיל "מילת הפעלה". אם הזיהוי לא עובד — בהגדרות הטלפון בודקים ש"זיהוי דיבור של Google" מותקן ושהעברית הורדה (עובד גם בלי אינטרנט).',
              style: TextStyle(fontSize: 14, color: RK.muted, height: 1.4)),
          const SizedBox(height: 18),
          // ---------- פקודות משלכם ----------
          Row(children: [
            const Expanded(child: Text('פקודות משלכם (רצף פעולות)', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            IconButton.filledTonal(tooltip: 'הוספת פקודה', onPressed: () => _editCustom(), icon: const Icon(Icons.add)),
          ]),
          Text('ממציאים משפט, והרובוט מבצע רצף פעולות. למשל "מסיבה" ← ריקוד, סיבוב, צפצוף.', style: TextStyle(color: RK.muted)),
          const SizedBox(height: 6),
          if (s.custom.isEmpty)
            OutlinedButton.icon(onPressed: () => _editCustom(), icon: const Icon(Icons.add), label: const Text('הוספת פקודה ראשונה'))
          else
            Card(
              child: Column(children: [
                for (final c in s.custom)
                  ListTile(
                    leading: const Icon(Icons.record_voice_over),
                    title: Text('"${c.phrase}"', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(c.actions.map((a) => '${actionInfo[a]!.emoji} ${actionInfo[a]!.name}').join(' ← ')),
                    trailing: const Icon(Icons.edit, size: 20),
                    onTap: () => _editCustom(c),
                  ),
              ]),
            ),
          const SizedBox(height: 18),
          // ---------- מתקדם ----------
          const Text('הגדרות מתקדמות', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Card(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: SegmentedButton<String>(
                  segments: const [ButtonSegment(value: 'he', label: Text('עברית')), ButtonSegment(value: 'en', label: Text('English'))],
                  selected: {s.lang},
                  onSelectionChanged: (v) {
                    s.lang = v.first;
                    _save();
                  },
                ),
              ),
              SwitchListTile(
                title: const Text('מילת הפעלה'),
                subtitle: Text('הרובוט מגיב רק כשאומרים קודם "${s.wake}" (חוץ מ"עצור")'),
                value: s.wakeWord,
                onChanged: (v) {
                  s.wakeWord = v;
                  _save();
                },
              ),
              if (s.wakeWord)
                ListTile(
                  title: const Text('המילה'),
                  subtitle: Text(s.wake),
                  trailing: const Icon(Icons.edit),
                  onTap: () async {
                    final ctl = TextEditingController(text: s.wake);
                    final r = await showDialog<String>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('מילת הפעלה'),
                        content: TextField(controller: ctl, autofocus: true, maxLength: 16),
                        actions: [FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('שמירה'))],
                      ),
                    );
                    if (r != null && r.isNotEmpty) {
                      s.wake = r;
                      _save();
                    }
                  },
                ),
              SwitchListTile(
                title: const Text('הקשבה רציפה'),
                subtitle: const Text('ממשיך להקשיב אחרי כל פקודה. כבוי = לוחצים 🎤 לכל פקודה'),
                value: s.continuous,
                onChanged: (v) {
                  s.continuous = v;
                  _save();
                },
              ),
              SwitchListTile(
                title: const Text('מספר פעמים'),
                subtitle: const Text('"קדימה 3 פעמים" חוזר על הפעולה'),
                value: s.numbers,
                onChanged: (v) {
                  s.numbers = v;
                  _save();
                },
              ),
              SwitchListTile(
                title: const Text('להציג על הבקר מה הובן'),
                subtitle: const Text('שם הפקודה מופיע על מסך הבקר'),
                value: s.speakBack,
                onChanged: (v) {
                  s.speakBack = v;
                  _save();
                },
              ),
            ]),
          ),
          const SizedBox(height: 10),
          const Text('מילים משלכם', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          Text('אפשר להוסיף לכל פקודה מילים נוספות — גם שמות מצחיקים.', style: TextStyle(color: RK.muted)),
          const SizedBox(height: 6),
          Card(
            child: Column(children: [
              for (final a in RobotAction.values)
                ListTile(
                  dense: true,
                  leading: Text(actionInfo[a]!.emoji, style: const TextStyle(fontSize: 22)),
                  title: Text(actionInfo[a]!.name),
                  subtitle: Text((s.extra[a.name] ?? []).isEmpty ? '—' : s.extra[a.name]!.join(', ')),
                  trailing: const Icon(Icons.edit, size: 20),
                  onTap: () => _editWords(a),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              s = VoiceSettings();
              _save();
            },
            icon: const Icon(Icons.restart_alt),
            label: const Text('חזרה להגדרות הרגילות'),
          ),
        ]),
      ),
    );
  }
}
