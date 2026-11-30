import 'package:flutter/material.dart';

import '../main.dart';
import 'blocks_screen.dart';
import 'cards_screen.dart';
import 'gallery_screen.dart';
import 'connect_screen.dart';
import 'hand_magic_screen.dart';
import 'robot_guide_screen.dart';
import 'rules_screen.dart';
import 'theme.dart';
import 'voice_screen.dart';
import 'welcome_screen.dart' show shareApp;
import '../vision/camera_rules.dart';

class ModeScreen extends StatelessWidget {
  const ModeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = app.current;
    return Scaffold(
      appBar: AppBar(
        title: Text(p == null ? 'Robokeff AI Play' : 'שלום ${p.name}'),
        actions: [
          IconButton(tooltip: 'שיתוף בוואטסאפ', icon: const Icon(Icons.share), onPressed: () => shareApp(context)),
          IconButton(
            tooltip: 'החלפת שחקן',
            icon: const Icon(Icons.logout),
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('איך משחקים היום?', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            _ModeCard(
              color: RK.blue,
              title: 'רובוט וירטואלי',
              subtitle: 'רובוט על המסך. מתחילים מיד, בלי חומרה.',
              icon: Icons.smart_toy_outlined,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HandMagicScreen(useM5: false))),
            ),
            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFFF08A00),
              title: 'רובוט M5 אמיתי',
              subtitle: 'מתחברים ב-Bluetooth לבקר. התנועה עדיין בבדיקות חומרה.',
              icon: Icons.bluetooth,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConnectScreen())),
            ),
            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFF1F8A5B),
              title: 'שלט ג\'ויסטיק',
              subtitle: 'נוהגים ברובוט עם האגודל — ברובוט הווירטואלי, וב-M5 כשהוא מחובר.',
              icon: Icons.sports_esports,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HandMagicScreen(useM5: app.m5.isConnected, startJoystick: true))),
            ),
            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFFB45309),
              title: 'פקודות קוליות',
              subtitle: 'אומרים "קדימה", "עצור", "אדום" או "כתוב שלום" — הסבר, בדיקה והגדרות מתקדמות.',
              icon: Icons.mic,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VoiceScreen())),
            ),
            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFF0B4F8A),
              title: 'הכירו את רובוט M5',
              subtitle: 'הבקר, יציאות P1–P3 ו-M1–M2, מסך הלד, בטיחות ופתרון תקלות — עם מפת חיבורים.',
              icon: Icons.menu_book,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RobotGuideScreen())),
            ),
            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFF7C3AED),
              title: 'הכללים שלי',
              subtitle: 'אתם קובעים מה הרובוט עושה בכל סימן — פעולה אחת או רצף.',
              icon: Icons.tune,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RulesScreen())),
            ),
            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFF0891B2),
              title: 'מתכנתים בבלוקים',
              subtitle: 'לולאות, תנאים וחיישנים: מרחק, הטיה, צבע ומגע — במסך או ברובוט.',
              icon: Icons.extension,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BlocksHomeScreen())),
            ),            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFFC0306A),
              title: 'גלריית ציורים ומנגינות',
              subtitle: 'מציירים למסך הלד של הרובוט ומלחינים מנגינות — ומוסיפים לתוכניות.',
              icon: Icons.palette,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GalleryScreen())),
            ),            const SizedBox(height: 14),
            _ModeCard(
              color: const Color(0xFFD7263D),
              title: 'כרטיסי Aikeff',
              subtitle: 'כל הכרטיסים שהרובוט מכיר: תמרורים, מספרים, צורות, חיות ודמויות — והדפסה.',
              icon: Icons.style,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CardsScreen())),
            ),            const SizedBox(height: 24),
            const Text('מצבי מצלמה', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('בחרו איך שולטים ברובוט הווירטואלי', style: TextStyle(color: RK.muted)),
            const SizedBox(height: 10),
            for (final e in cameraModes.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: RK.navy,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HandMagicScreen(useM5: false, mode: e.key))),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.value.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 4),
                        Text(e.value.rules.map((r) => '${r.$1} ← ${r.$2}').join(' · '), style: TextStyle(fontSize: 14, color: RK.muted)),
                      ]),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final Color color;
  final String title, subtitle;
  final IconData icon;
  final VoidCallback onTap;
  const _ModeCard({required this.color, required this.title, required this.subtitle, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: RK.navy,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
              child: Icon(icon, size: 34, color: RK.text),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(subtitle, style: TextStyle(fontSize: 15, color: RK.muted)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
