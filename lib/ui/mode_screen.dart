import 'package:flutter/material.dart';

import '../main.dart';
import 'connect_screen.dart';
import 'hand_magic_screen.dart';
import 'theme.dart';

class ModeScreen extends StatelessWidget {
  const ModeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = app.current;
    return Scaffold(
      appBar: AppBar(
        title: Text(p == null ? 'Robokeff AI Play' : 'שלום ${p.name}'),
        actions: [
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
            const SizedBox(height: 24),
            const Text('משחקים', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            const _Soon('קסם הידיים', 'זמין עכשיו', true),
            const _Soon('קסם הצבעים', 'בקרוב', false),
            const _Soon('נהג בלי ידיים (פנים)', 'בקרוב', false),
            const _Soon('קופצים לסיום', 'בקרוב', false),
            const _Soon('מתכנתים בכרטיסים', 'בקרוב', false),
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
              child: Icon(icon, size: 34, color: Colors.white),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(fontSize: 15, color: RK.muted)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Soon extends StatelessWidget {
  final String title, badge;
  final bool ready;
  const _Soon(this.title, this.badge, this.ready);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 17))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: ready ? RK.green : RK.orange, borderRadius: BorderRadius.circular(99)),
            child: Text(badge, style: const TextStyle(color: RK.night, fontWeight: FontWeight.w700, fontSize: 13)),
          ),
        ]),
      ),
    );
  }
}
