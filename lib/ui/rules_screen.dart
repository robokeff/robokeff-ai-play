import 'package:flutter/material.dart';

import '../game_engine/actions.dart';
import '../game_engine/rules.dart';
import '../gesture_rules/gesture.dart';
import '../main.dart';
import '../vision/camera_rules.dart';
import 'theme.dart';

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
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
            for (final a in RobotAction.values) _ActionTile(a, onTap: () => Navigator.pop(c, a)),
          ]),
        ),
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
                  if (!rules.isContinuous(g) && rules.effective(g).isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text('רץ פעם אחת בכל פעם שמראים את הסימן', style: TextStyle(fontSize: 13, color: RK.muted)),
                    ),
                ]),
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
  const _ActionTile(this.a, {required this.onTap});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        height: 84,
        child: Material(
          color: RK.navy2,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(actionInfo[a]!.emoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(height: 4),
              Text(actionInfo[a]!.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}
