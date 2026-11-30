import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../vision/cards.dart';
import 'theme.dart';

/// מדריך הכרטיסים: כל הכרטיסים שהאפליקציה מכירה, מה כל אחד עושה, והדפסה.
class CardsScreen extends StatelessWidget {
  const CardsScreen({super.key});

  static const pdfUrl = 'https://github.com/robokeff/robokeff-ai-play/raw/main/docs/Aikeff-cards.pdf';

  static const catColors = {
    CardCategory.basic: Color(0xFF2457F5),
    CardCategory.sign: Color(0xFFD7263D),
    CardCategory.number: Color(0xFF7C3AED),
    CardCategory.shape: Color(0xFF0891B2),
    CardCategory.animal: Color(0xFF1F8A5B),
    CardCategory.character: Color(0xFFF08A00),
  };

  Future<void> _print(BuildContext context) async {
    final ok = await launchUrl(Uri.parse(pdfUrl), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('לא הצלחנו לפתוח את קובץ ההדפסה')));
    }
  }

  void _showQr(BuildContext context, RobotCard c) {
    showDialog<void>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: Colors.white,
        title: Text(c.name, textAlign: TextAlign.center, style: const TextStyle(color: RK.navyFixed, fontWeight: FontWeight.w800)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 240, height: 240, child: QrImageView(data: 'ROBOKEFF:${c.code}', backgroundColor: Colors.white)),
          const SizedBox(height: 10),
          Text(c.action, textAlign: TextAlign.center, style: const TextStyle(color: RK.navyFixed, fontSize: 16)),
          const SizedBox(height: 6),
          const Text('אפשר להראות את המסך הזה למצלמה של טלפון אחר', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFF4A5578), fontSize: 13)),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('סגירה'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('כרטיסי Aikeff')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Text('אלה כל הכרטיסים שהאפליקציה מכירה. במצב "כרטיסים" מראים כרטיס מודפס למצלמה, והרובוט עושה את הפעולה.',
              style: TextStyle(fontSize: 16, color: RK.muted, height: 1.4)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _print(context),
            icon: const Icon(Icons.print),
            label: Text('הדפסת כל ${robotCards.length} הכרטיסים (PDF)'),
          ),
          const SizedBox(height: 6),
          Text('9 כרטיסים בכל דף A4. גוזרים לפי הקו המקווקו.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: RK.muted)),
          for (final cat in CardCategory.values) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Row(children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: catColors[cat], shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(cardCategoryNames[cat]!, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
            ),
            for (final c in robotCards.where((c) => c.category == cat))
              Card(
                child: ListTile(
                  onTap: () => _showQr(context, c),
                  leading: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: catColors[cat], borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.qr_code_2, color: Colors.white),
                  ),
                  title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(c.isProgram ? '${c.action} · פעם אחת' : '${c.action} · כל עוד מראים'),
                  trailing: Icon(Icons.chevron_left, color: RK.muted),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}
