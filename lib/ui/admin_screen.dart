import 'package:flutter/material.dart';

import '../gesture_rules/gesture.dart';
import '../main.dart';
import 'connect_screen.dart';
import 'login_screen.dart' show askName;
import 'pin_pad.dart';
import 'theme.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  static const _gestureNames = {
    Gesture.openHand: 'יד פתוחה',
    Gesture.fist: 'אגרוף',
    Gesture.handLeft: 'יד שמאלה',
    Gesture.handRight: 'יד ימינה',
  };
  static const _cmdNames = {
    RobotCommand.forward: 'קדימה',
    RobotCommand.stop: 'עצור',
    RobotCommand.turnLeft: 'פנייה שמאלה',
    RobotCommand.turnRight: 'פנייה ימינה',
  };

  Future<void> _changeAdminPin() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          appBar: AppBar(),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: PinPad(
                title: 'קוד מנהל חדש',
                subtitle: 'הקישו 4 ספרות',
                onComplete: (pin) async {
                  await app.pins.setAdminPin(pin);
                  if (c.mounted) Navigator.pop(c);
                  return null;
                },
              ),
            ),
          ),
        ),
      ),
    );
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('קוד המנהל עודכן')));
  }

  @override
  Widget build(BuildContext context) {
    final players = app.pins.players;
    return Scaffold(
      appBar: AppBar(title: const Text('לוח ניהול')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          const Text('שחקנים', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (players.isEmpty) const Text('עדיין אין שחקנים', style: TextStyle(color: RK.muted)),
          for (final p in players)
            Card(
              color: RK.navy,
              child: ListTile(
                leading: RobotAvatar(color: Color(p.color), size: 44),
                title: Text(p.name),
                subtitle: Text(p.pinHash == null ? 'יבחר קוד חדש בכניסה' : 'קוד פעיל'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'איפוס קוד',
                    icon: const Icon(Icons.lock_reset, color: RK.orange),
                    onPressed: () async {
                      await app.pins.resetPin(p);
                      setState(() {});
                    },
                  ),
                  IconButton(
                    tooltip: 'מחיקה',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await app.pins.removePlayer(p);
                      setState(() {});
                    },
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () async {
              final name = await askName(context);
              if (name == null) return;
              await app.pins.addPlayer(name, RK.playerColors[players.length % RK.playerColors.length]);
              setState(() {});
            },
            icon: const Icon(Icons.person_add),
            label: const Text('הוספת שחקן'),
          ),
          const SizedBox(height: 24),
          const Text('הגדרות מחוות', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final g in _gestureNames.keys)
            Card(
              color: RK.navy,
              child: ListTile(
                title: Text(_gestureNames[g]!),
                trailing: DropdownButton<RobotCommand>(
                  value: app.mapping.commandFor(g),
                  items: [for (final c in RobotCommand.values) DropdownMenuItem(value: c, child: Text(_cmdNames[c]!))],
                  onChanged: (c) {
                    if (c == null) return;
                    app.setMapping(app.mapping.withChange(g, c));
                    setState(() {});
                  },
                ),
              ),
            ),
          TextButton(
            onPressed: () {
              app.setMapping(GestureMapping.standard);
              setState(() {});
            },
            child: const Text('חזרה למחוות המקוריות'),
          ),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConnectScreen())),
            icon: const Icon(Icons.bluetooth),
            label: const Text('בדיקת חיבור לרובוט'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _changeAdminPin, icon: const Icon(Icons.key), label: const Text('שינוי קוד מנהל')),
        ]),
      ),
    );
  }
}
