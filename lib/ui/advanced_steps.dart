import 'package:flutter/material.dart';

import '../blocks/blocks.dart';
import '../game_engine/actions.dart';
import '../gesture_rules/gesture.dart';
import '../media/melody.dart';
import 'blocks_screen.dart';
import 'theme.dart';

/// כפתור מהיר להוספה מתקדמת: נורה, מנועים, צליל, מנגינה, טקסט, חזרה.
class QuickAdd {
  final String emoji, label;
  final List<Block> Function(List<Block> current) apply;
  const QuickAdd(this.emoji, this.label, this.apply);
}

final quickAdds = <QuickAdd>[
  QuickAdd('💡', 'נורה', (c) => [...c, Block(BlockType.led, led: 2), Block(BlockType.wait, seconds: 1)]),
  QuickAdd('⚙️', 'מנועים', (c) => [...c, Block(BlockType.motorOn, motor: RobotCommand.forward), Block(BlockType.wait, seconds: 1), Block(BlockType.stop)]),
  QuickAdd('🔔', 'צליל', (c) => [...c, Block(BlockType.beep)]),
  QuickAdd('🎵', 'מנגינה', (c) => [...c, Block(BlockType.melody, melody: Melody.presets.first)]),
  QuickAdd('🔤', 'טקסט', (c) => [...c, Block(BlockType.text, text: 'שלום')]),
  QuickAdd('🔁', 'חזור X פעמים', (c) => [Block(BlockType.repeat, times: 3, body: c.isEmpty ? [Block(BlockType.action, action: RobotAction.forward)] : c)]),
];

/// הופך רצף פעולות פשוט לתוכנית בלוקים (כדי להמשיך ממנו).
List<Block> blocksFromActions(List<RobotAction> acts) => [for (final a in acts) Block(BlockType.action, action: a)];

/// תקציר קצר של תוכנית (שורה אחת).
String programSummary(List<Block> p) {
  final s = p.map(describe).join(' ← ');
  return s.length > 90 ? '${s.substring(0, 90)}…' : s;
}

/// פותח את עורך הבלוקים לתוכנית של כלל/כרטיס.
Future<void> openProgramEditor(BuildContext context, String name, List<Block> blocks, Future<void> Function(List<Block>) save) async {
  final p = BlockProgram(name, blocks);
  await Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => BlockEditorScreen(program: p, all: [p], onChanged: () => save(p.blocks))),
  );
  await save(p.blocks);
}

/// שורת האייקונים + תקציר התוכנית, לכלל או לכרטיס.
class AdvancedSteps extends StatelessWidget {
  final String name;
  final List<Block>? program;
  final List<RobotAction> actions; // הפעולות הפשוטות — נקודת התחלה לתוכנית
  final Future<void> Function(List<Block>? program) onChanged;
  const AdvancedSteps({super.key, required this.name, required this.program, required this.actions, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final p = program;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (p != null) ...[
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: RK.blue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
          child: Text('🧩 ${programSummary(p)}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 6),
        Row(children: [
          TextButton.icon(
            onPressed: () => openProgramEditor(context, name, p, onChanged),
            icon: const Icon(Icons.extension, size: 18),
            label: const Text('עריכה בבלוקים'),
          ),
          TextButton.icon(
            onPressed: () => onChanged(null),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: const Text('ביטול התוכנית'),
          ),
        ]),
      ],
      Text(p == null ? 'הוספה מתקדמת (פועל בטלפון וברובוט):' : 'להוסיף עוד:', style: TextStyle(color: RK.muted, fontSize: 13)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final q in quickAdds)
          ActionChip(
            avatar: Text(q.emoji, style: const TextStyle(fontSize: 16)),
            label: Text(q.label),
            onPressed: () async {
              final next = q.apply(p ?? blocksFromActions(actions));
              await onChanged(next);
              if (context.mounted) await openProgramEditor(context, name, next, onChanged);
            },
          ),
      ]),
    ]);
  }
}
