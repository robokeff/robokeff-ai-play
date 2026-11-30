import 'package:flutter/material.dart';

import '../game_engine/actions.dart';
import '../game_engine/rules.dart';
import '../gesture_rules/gesture.dart';
import '../main.dart';
import '../vision/camera_rules.dart';
import '../vision/cards.dart';
import 'advanced_steps.dart';
import 'cards_screen.dart';
import 'theme.dart';
import 'voice_screen.dart';

/// "הכללים שלי": הילד קובע מה הרובוט עושה כשהוא מראה כל סימן.
/// רמה 1 — פעולה אחת לכל סימן. רמה 2 — רצף של עד 6 פעולות.
class RulesScreen extends StatefulWidget {
  final CameraMode mode;
  const RulesScreen({super.key, this.mode = CameraMode.hand});
  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  late RuleSet rules = app.rulesFor(app.current);
  late CameraMode mode = widget.mode == CameraMode.cards || widget.mode == CameraMode.jump ? CameraMode.hand : widget.mode;

  Future<void> _save() async {
    await app.saveRules(app.current, rules);
    setState(() {});
  }

  Future<void> _pickAction(Gesture g, {int? replaceIndex}) async {
    final a = await showModalBottomSheet<RobotAction>(
      context: context,
      backgroundColor: RK.navy,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.62),
      builder: (c) => SafeArea(
        child: LayoutBuilder(builder: (c2, box) {
          // מתאים את גודל הכפתורים לרוחב המכשיר: 4 בטלפון, 6 בטאבלט
          final cols = box.maxWidth > 600 ? 6 : (box.maxWidth > 380 ? 4 : 3);
          final w = (box.maxWidth - 24 - (cols - 1) * 6) / cols;
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final a in RobotAction.values) _ActionTile(a, width: w, onTap: () => Navigator.pop(c, a)),
            ]),
          );
        }),
      ),
    );
    if (a == null) return;
    final list = [...rules.actionsFor(g)];
    if (rules.level == 1) {
      rules.set(g, [a]);
    } else if (replaceIndex != null && replaceIndex < list.length) {
      list[replaceIndex] = a;
      rules.set(g, list);
    } else if (list.length < RuleSet.maxSteps) {
      rules.set(g, [...list, a]);
    }
    await _save();
  }

  Future<void> _editMove(PoseMove m) =>
      _editSeq('${poseMoveEmoji[m]} ${poseMoveNames[m]}', app.poseMoveActions(m), (l) => app.setPoseMoveActions(m, l));

  Future<void> _editColor(ExtraColor c) =>
      _editSeq('צבע ${extraColorNames[c]}', app.extraColorActions(c), (l) => app.setExtraColorActions(c, l));

  /// עורך רצף פעולות (עד 6). רשימה ריקה + "ברירת מחדל" = חזרה להגדרה הרגילה.
  Future<void> _editSeq(String title, List<RobotAction> current, Future<void> Function(List<RobotAction>?) save) async {
    var list = [...current];
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              Text('⏫/⏬ = נוסע בלי הגבלה עד שמראים עצירה', style: TextStyle(color: RK.muted, fontSize: 13)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (i, a) in list.indexed)
                  InputChip(label: Text('${i + 1}. ${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'), onDeleted: () => setSheet(() => list.removeAt(i))),
              ]),
              const Divider(height: 22),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in RobotAction.values)
                  ActionChip(label: Text('${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'), onPressed: list.length >= 6 ? null : () => setSheet(() => list.add(a))),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('שמירה'))),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      list = [];
                      Navigator.pop(ctx, true);
                    },
                    child: const Text('ברירת מחדל'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    await save(list.isEmpty ? null : list);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final modeKey = mode.name;
    return Scaffold(
      appBar: AppBar(title: const Text('הכללים שלי')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Text('אתם קובעים מה הרובוט עושה! בחרו לכל סימן מה יקרה.', style: TextStyle(fontSize: 16, color: RK.muted)),
          const SizedBox(height: 14),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 1, label: Text('רמה 1: פעולה אחת'), icon: Icon(Icons.looks_one)),
              ButtonSegment(value: 2, label: Text('רמה 2: רצף'), icon: Icon(Icons.format_list_numbered)),
            ],
            selected: {rules.level},
            onSelectionChanged: (v) {
              rules.level = v.first;
              _save();
            },
          ),
          const SizedBox(height: 14),
          Text('הסימנים במצב:', style: TextStyle(color: RK.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 6, children: [
            for (final m in [CameraMode.hand, CameraMode.face, CameraMode.expressions, CameraMode.pose, CameraMode.color, CameraMode.ball])
              ChoiceChip(label: Text(cameraModes[m]!.name), selected: m == mode, onSelected: (_) => setState(() => mode = m)),
          ]),
          const SizedBox(height: 12),
          for (final g in RuleSet.signs)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('כשאני מראה: ${signName(g, modeKey)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                    if (rules.level == 2 && rules.actionsFor(g).length > 1)
                      Text('${rules.actionsFor(g).length} פעולות', style: TextStyle(color: RK.muted, fontSize: 13)),
                  ]),
                  const SizedBox(height: 10),
                  Text('הרובוט עושה:', style: TextStyle(color: RK.muted)),
                  const SizedBox(height: 8),
                  if (rules.level == 1)
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final a in RobotAction.values)
                        ChoiceChip(
                          label: Text('${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'),
                          selected: rules.effective(g).firstOrNull == a,
                          onSelected: (_) {
                            rules.set(g, [a, ...rules.actionsFor(g).skip(1)]);
                            _save();
                          },
                        ),
                    ])
                  else
                    Wrap(spacing: 6, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      for (final (i, a) in rules.actionsFor(g).indexed) ...[
                        InputChip(
                          label: Text('${i + 1}. ${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'),
                          onPressed: () => _pickAction(g, replaceIndex: i),
                          onDeleted: () {
                            final l = [...rules.actionsFor(g)]..removeAt(i);
                            rules.set(g, l);
                            _save();
                          },
                        ),
                        if (i < rules.actionsFor(g).length - 1) Icon(Icons.arrow_back, size: 16, color: RK.muted),
                      ],
                      if (rules.actionsFor(g).length < RuleSet.maxSteps)
                        ActionChip(avatar: const Icon(Icons.add), label: const Text('הוספה'), onPressed: () => _pickAction(g)),
                    ]),
                  const Divider(height: 22),
                  AdvancedSteps(
                    name: 'כשמראים: ${signName(g, modeKey)}',
                    program: rules.programFor(g),
                    actions: rules.effective(g),
                    onChanged: (p) async {
                      rules.setProgram(g, p);
                      await _save();
                    },
                  ),
                  if (rules.programFor(g) != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('🧩 התוכנית המתקדמת רצה במקום הפעולות שלמעלה', style: TextStyle(fontSize: 13, color: RK.accentText)),
                    ),
                  if (!rules.isContinuous(g) && rules.effective(g).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('רץ פעם אחת בכל פעם שמראים את הסימן', style: TextStyle(fontSize: 13, color: RK.muted)),
                    ),
                ]),
              ),
            ),
          if (mode == CameraMode.hand) ...[
            const SizedBox(height: 18),
            const Text('שליטה באצבעות', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text('מרימים אצבע אחת או כמה — וכל אחת עושה משהו אחר. לוחצים כדי לקבוע.', style: TextStyle(color: RK.muted)),
            const SizedBox(height: 6),
            for (final f in FingerSign.values)
              Card(
                child: ListTile(
                  leading: Text(fingerEmoji[f]!, style: const TextStyle(fontSize: 28)),
                  title: Text(fingerNames[f]!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(app.fingerActions(f).isEmpty
                      ? 'לא עושה כלום'
                      : app.fingerActions(f).map((a) => '${actionInfo[a]!.emoji} ${actionInfo[a]!.name}').join(' ← ')),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _editSeq('${fingerEmoji[f]} ${fingerNames[f]}', app.fingerActions(f), (l) => app.setFingerActions(f, l)),
                ),
              ),
          ],
          if (mode == CameraMode.color) ...[
            const SizedBox(height: 18),
            const Text('צבעים נוספים', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text('מעבר לירוק, אדום, כחול וצהוב — קובעים מה עושה כל צבע. בלי פעולות = הצבע לא עושה כלום.', style: TextStyle(color: RK.muted)),
            const SizedBox(height: 6),
            for (final c in ExtraColor.values)
              Card(
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: Color(extraColorArgb[c]!), radius: 16),
                  title: Text(extraColorNames[c]!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(app.extraColorActions(c).isEmpty
                      ? 'לא עושה כלום'
                      : app.extraColorActions(c).map((a) => '${actionInfo[a]!.emoji} ${actionInfo[a]!.name}').join(' ← ')),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _editColor(c),
                ),
              ),
          ],
          if (mode == CameraMode.pose) ...[
            const SizedBox(height: 18),
            const Text('תנועות גוף נוספות', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            Text('ידיים פתוחות לצדדים, ידיים שלובות, הרמת רגל ימין או שמאל. לוחצים כדי לקבוע מה קורה.', style: TextStyle(color: RK.muted)),
            const SizedBox(height: 6),
            for (final m in PoseMove.values)
              Card(
                child: ListTile(
                  leading: Text(poseMoveEmoji[m]!, style: const TextStyle(fontSize: 28)),
                  title: Text(poseMoveNames[m]!, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(app.poseMoveActions(m).map((a) => '${actionInfo[a]!.emoji} ${actionInfo[a]!.name}').join(' ← ')),
                  trailing: const Icon(Icons.edit),
                  onTap: () => _editMove(m),
                ),
              ),
          ],
          // ---------- פקודות קוליות ----------
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('🎤 פקודות קוליות', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('איך מפעילים: במסך המשחק לוחצים על 🎤 למעלה ואומרים "קדימה", "עצור", "אדום" או "כתוב שלום". '
                    'לחיצה ארוכה על 🎤 פותחת הסבר והגדרות. אפשר גם להמציא משפט משלכם עם רצף פעולות.',
                    style: TextStyle(color: RK.muted, height: 1.4)),
                const SizedBox(height: 8),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceScreen())).then((_) => setState(() {})),
                  icon: const Icon(Icons.mic),
                  label: Text(app.voice.custom.isEmpty ? 'הוספת פקודות קוליות ובדיקה' : '${app.voice.custom.length} פקודות משלכם · עריכה ובדיקה'),
                ),
              ]),
            ),
          ),
          // ---------- בטלפון וברובוט ----------
          const SizedBox(height: 18),
          const Text('בטלפון וברובוט', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('איפה מתנגנים צלילים ומנגינות?', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('בשניהם'), icon: Icon(Icons.devices)),
                    ButtonSegment(value: 1, label: Text('בטלפון'), icon: Icon(Icons.phone_android)),
                    ButtonSegment(value: 2, label: Text('ברובוט'), icon: Icon(Icons.smart_toy)),
                  ],
                  selected: {app.soundTarget},
                  onSelectionChanged: (v) async {
                    await app.setSoundTarget(v.first);
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('להציג את שם הכרטיס על מסך הבקר'),
                  value: app.showCardNames,
                  onChanged: (v) async {
                    await app.setShowCardNames(v);
                    setState(() {});
                  },
                ),
                Text('בטלפון: הרובוט הווירטואלי זז, הנורה שלו מתחלפת, הטקסט מופיע על המסך. ברובוט: אותו דבר על הבקר האמיתי.',
                    style: TextStyle(fontSize: 13, color: RK.muted, height: 1.4)),
              ]),
            ),
          ),
          // ---------- הכרטיסים ----------
          const SizedBox(height: 18),
          Row(children: [
            const Expanded(child: Text('מה כל כרטיס עושה', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CardsScreen())).then((_) => setState(() {})),
              icon: const Icon(Icons.print, size: 18),
              label: const Text('הדפסה'),
            ),
          ]),
          Text('לוחצים על כרטיס כדי לקבוע מה הוא עושה.', style: TextStyle(color: RK.muted)),
          const SizedBox(height: 6),
          for (final c in robotCards)
            Card(
              child: ListTile(
                dense: true,
                leading: CircleAvatar(backgroundColor: cardCategoryColors[c.category], child: const Icon(Icons.qr_code_2, color: Colors.white, size: 20)),
                title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(cardSummary(c), style: TextStyle(color: cardIsCustom(c) ? RK.accentText : null)),
                trailing: const Icon(Icons.edit),
                onTap: () async {
                  await editCard(context, c);
                  if (mounted) setState(() {});
                },
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () {
              rules = RuleSet(level: rules.level);
              _save();
            },
            icon: const Icon(Icons.restart_alt),
            label: const Text('חזרה לכללים הרגילים'),
          ),
        ]),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final RobotAction a;
  final VoidCallback onTap;
  final double width;
  const _ActionTile(this.a, {required this.onTap, this.width = 80});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: 62,
        child: Material(
          color: RK.navy2,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(actionInfo[a]!.emoji, style: const TextStyle(fontSize: 20)),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: FittedBox(fit: BoxFit.scaleDown, child: Text(actionInfo[a]!.name, maxLines: 1, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
              ),
            ]),
          ),
        ),
      );
}
