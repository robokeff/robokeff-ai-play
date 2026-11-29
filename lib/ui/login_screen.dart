import 'package:flutter/material.dart';

import '../auth/pin_store.dart';
import '../main.dart';
import '../update/updater.dart';
import 'admin_screen.dart';
import 'mode_screen.dart';
import 'pin_pad.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
  }

  Future<void> _checkUpdate() async {
    final u = await Updater.check();
    if (u == null || !mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('יש עדכון חדש!'),
        content: Text('${u.name}\n\n${u.notes}'.trim()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('אחר כך')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('לעדכן עכשיו')),
        ],
      ),
    );
    if (go == true) await Updater.install(u);
  }

  void _openPin(Player? p) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => _PinScreen(player: p))).then((_) => setState(() {}));
  }

  Future<void> _addPlayer() async {
    final name = await askName(context);
    if (name == null) return;
    final color = RK.playerColors[app.pins.players.length % RK.playerColors.length];
    final p = await app.pins.addPlayer(name, color);
    if (mounted) _openPin(p);
  }

  @override
  Widget build(BuildContext context) {
    final players = app.pins.players;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
          child: Column(
            children: [
              const RobotAvatar(color: RK.blue, size: 72),
              const SizedBox(height: 12),
              const Text('מי משחק היום?', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(players.isEmpty ? 'הוסיפו את השחקן הראשון' : 'בחרו את הרובוט שלכם',
                  style: const TextStyle(fontSize: 17, color: RK.muted)),
              const SizedBox(height: 24),
              Expanded(
                child: GridView.count(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  children: [
                    for (final p in players)
                      Material(
                        color: RK.navy,
                        borderRadius: BorderRadius.circular(26),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(26),
                          onTap: () => _openPin(p),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            RobotAvatar(color: Color(p.color)),
                            const SizedBox(height: 10),
                            Text(p.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56), foregroundColor: Colors.white),
                onPressed: _addPlayer,
                child: const Text('+ שחקן חדש', style: TextStyle(fontSize: 17)),
              ),
              TextButton(onPressed: () => _openPin(null), child: const Text('כניסת מנהל', style: TextStyle(color: RK.muted))),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> askName(BuildContext context) async {
  final ctl = TextEditingController();
  final name = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('איך קוראים לך?'),
      content: TextField(controller: ctl, autofocus: true, maxLength: 16, decoration: const InputDecoration(hintText: 'שם')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('ביטול')),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('המשך')),
      ],
    ),
  );
  return (name == null || name.isEmpty) ? null : name;
}

/// מסך קוד: [player] = null → כניסת מנהל.
class _PinScreen extends StatefulWidget {
  final Player? player;
  const _PinScreen({required this.player});
  @override
  State<_PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<_PinScreen> {
  String? _firstNewPin; // לבחירת קוד חדש: מקלידים פעמיים

  bool get _choosing => widget.player != null && widget.player!.pinHash == null;

  void _goAdmin() => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AdminScreen()));

  Future<String?> _onPin(String pin) async {
    final p = widget.player;
    final logic = app.pins.logic;
    if (p == null) {
      if (logic.isAdmin(pin)) {
        _goAdmin();
        return null;
      }
      return 'קוד מנהל לא נכון';
    }
    if (_choosing) {
      if (logic.isAdmin(pin)) return 'בחרו קוד אחר';
      if (_firstNewPin == null) {
        setState(() => _firstNewPin = pin);
        return 'מעולה! הקישו שוב לאישור';
      }
      if (_firstNewPin != pin) {
        setState(() => _firstNewPin = null);
        return 'הקודים לא זהים. מתחילים מחדש';
      }
      await app.pins.setPin(p, pin);
      _enter(p);
      return null;
    }
    switch (logic.check(p, pin, DateTime.now())) {
      case PinResult.ok:
        _enter(p);
        return null;
      case PinResult.admin:
        _goAdmin();
        return null;
      case PinResult.wrong:
        return 'אופס, לא נכון. נסו שוב!';
      case PinResult.locked:
        return 'יותר מדי ניסיונות. חכו דקה או קראו למורה';
      case PinResult.needsNewPin:
        setState(() {});
        return 'בחרו קוד חדש';
    }
  }

  void _enter(Player p) {
    app.current = p;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ModeScreen()), (r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: PinPad(
            header: RobotAvatar(color: p == null ? RK.orange : Color(p.color), size: 84),
            title: p == null ? 'כניסת מנהל' : 'שלום ${p.name}!',
            subtitle: p == null ? 'הקישו קוד מנהל' : (_choosing ? 'בחרו קוד סודי של 4 ספרות' : 'הקישו את הקוד הסודי שלכם'),
            onComplete: _onPin,
          ),
        ),
      ),
    );
  }
}
