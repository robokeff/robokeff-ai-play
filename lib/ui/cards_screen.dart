import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../game_engine/actions.dart';
import '../main.dart';
import '../vision/cards.dart';
import 'theme.dart';

const cardsPdfUrl = 'https://github.com/robokeff/robokeff-ai-play/raw/main/docs/Aikeff-cards.pdf';

const cardCategoryColors = {
  CardCategory.basic: Color(0xFF2457F5),
  CardCategory.sign: Color(0xFFD7263D),
  CardCategory.number: Color(0xFF7C3AED),
  CardCategory.shape: Color(0xFF0891B2),
  CardCategory.animal: Color(0xFF1F8A5B),
  CardCategory.character: Color(0xFFF08A00),
};

/// מדריך הכרטיסים: מה כל כרטיס עושה, קביעת פעולות משלכם, והדפסה.
class CardsScreen extends StatefulWidget {
  const CardsScreen({super.key});
  @override
  State<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  Map<String, List<RobotAction>> custom = app.cardActions;

  Future<void> _print() async {
    final ok = await launchUrl(Uri.parse(cardsPdfUrl), mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('לא הצלחנו לפתוח את קובץ ההדפסה')));
    }
  }

  void _showQr(RobotCard c) {
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(c.name, textAlign: TextAlign.center, style: const TextStyle(color: RK.navyFixed, fontWeight: FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 240, height: 240, child: QrImageView(data: 'ROBOKEFF:${c.code}', backgroundColor: Colors.white)),
          const SizedBox(height: 10),
          const Text('אפשר להראות את המסך הזה למצלמה של טלפון אחר', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF4A5578), fontSize: 13)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('סגירה'))],
      ),
    );
  }

  Future<void> _edit(RobotCard c) async {
    var list = [...(custom[c.code] ?? <RobotAction>[])];
    final saved = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('מה הכרטיס "${c.name}" יעשה?', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(list.isEmpty ? 'עכשיו: ${c.action} (ברירת מחדל)' : 'הרצף שלכם (עד 6 פעולות):', style: TextStyle(color: RK.muted)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (i, a) in list.indexed)
                  InputChip(
                    label: Text('${i + 1}. ${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'),
                    onDeleted: () => setSheet(() => list.removeAt(i)),
                  ),
              ]),
              const Divider(height: 22),
              const Text('הוספת פעולה:', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in RobotAction.values)
                  ActionChip(
                    label: Text('${actionInfo[a]!.emoji} ${actionInfo[a]!.name}'),
                    onPressed: list.length >= 6 ? null : () => setSheet(() => list.add(a)),
                  ),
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
                    child: const Text('חזרה לברירת מחדל'),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
    if (saved != true) return;
    await app.setCardActions(c.code, list.isEmpty ? null : list);
    setState(() => custom = app.cardActions);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('כרטיסי Aikeff')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Text('אלה כל הכרטיסים שהאפליקציה מכירה. במצב "כרטיסים" מראים כרטיס למצלמה והרובוט פועל. ✏️ = לקבוע מה הכרטיס עושה.',
              style: TextStyle(fontSize: 16, color: RK.muted, height: 1.4)),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _print, icon: const Icon(Icons.print), label: Text('הדפסת כל ${robotCards.length} הכרטיסים (PDF)')),
          const SizedBox(height: 6),
          Card(
            child: SwitchListTile(
              title: const Text('להציג את שם הכרטיס על מסך הבקר'),
              subtitle: Text('כשהרובוט מחובר והכרטיס מזוהה', style: TextStyle(color: RK.muted, fontSize: 13)),
              value: app.showCardNames,
              onChanged: (v) async {
                await app.setShowCardNames(v);
                setState(() {});
              },
            ),
          ),
          for (final cat in CardCategory.values) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Row(children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: cardCategoryColors[cat], shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(cardCategoryNames[cat]!, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
            ),
            for (final c in robotCards.where((c) => c.category == cat))
              Card(
                child: ListTile(
                  onTap: () => _showQr(c),
                  leading: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: cardCategoryColors[cat], borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.qr_code_2, color: Colors.white),
                  ),
                  title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    custom[c.code] != null
                        ? '✏️ ${custom[c.code]!.map((a) => actionInfo[a]!.name).join(' ← ')}'
                        : (c.isProgram ? '${c.action} · פעם אחת' : '${c.action} · כל עוד מראים'),
                    style: TextStyle(color: custom[c.code] != null ? RK.accentText : null),
                  ),
                  trailing: IconButton(tooltip: 'לקבוע מה הכרטיס עושה', icon: const Icon(Icons.edit), onPressed: () => _edit(c)),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}
