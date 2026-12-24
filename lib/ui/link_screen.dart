import 'package:flutter/material.dart';

import '../auth/pin_store.dart';
import '../main.dart';
import 'admin_screen.dart';
import 'login_screen.dart' show PinScreen;
import 'pin_pad.dart';
import 'theme.dart';

/// כניסת מורה/מנהל. מכשיר מחובר → קוד מנהל. מכשיר לא מחובר → קודם מחברים אותו למוסד.
class AdminGate extends StatelessWidget {
  const AdminGate({super.key});
  @override
  Widget build(BuildContext context) => app.pins.linked ? const PinScreen(player: null) : const LinkScreen();
}

class LinkScreen extends StatefulWidget {
  const LinkScreen({super.key});
  @override
  State<LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends State<LinkScreen> {
  final _ctl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _link() async {
    final code = _ctl.text.trim();
    if (code.length < 8) {
      setState(() => _error = 'קוד המוסד קצר מדי. מעתיקים אותו מלוח הניהול במכשיר שכבר מחובר');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await app.cloud.orgExists(code);
    if (ok == true) await app.cloud.setOrg(code);
    if (!mounted) return;
    if (ok != true) {
      setState(() {
        _busy = false;
        _error = ok == null ? 'אין חיבור לאינטרנט. בדקו את החיבור ונסו שוב' : 'לא נמצא מוסד עם הקוד הזה. בדקו שהעתקתם את כולו';
      });
      return;
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const PinScreen(player: null)));
  }

  @override
  Widget build(BuildContext context) {
    final legacy = app.pins.players.any((p) => p.pinHash != null);
    return Scaffold(
      appBar: AppBar(title: const Text('חיבור המכשיר למוסד')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 24), children: [
          Text('הניהול ורשימת התלמידים נפתחים רק במכשיר שמחובר למוסד.', style: TextStyle(fontSize: 16, color: RK.muted, height: 1.4)),
          const SizedBox(height: 18),
          if (legacy) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              onPressed: _busy ? null : () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const ClaimScreen())),
              icon: const Icon(Icons.key),
              label: const Text('המכשיר היה מחובר לפני העדכון'),
            ),
            const SizedBox(height: 22),
            Text('או חיבור עם קוד מוסד:', style: TextStyle(fontSize: 16, color: RK.muted)),
            const SizedBox(height: 8),
          ],
          TextField(
            controller: _ctl,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: false,
            textDirection: TextDirection.ltr,
            onSubmitted: (_) => _link(),
            decoration: InputDecoration(
              labelText: 'קוד מוסד',
              helperText: 'הקוד מופיע בלוח הניהול במכשיר שכבר מחובר',
              errorText: _error,
              errorMaxLines: 3,
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: _busy ? null : _link,
            child: _busy ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('חיבור'),
          ),
        ]),
      ),
    );
  }
}

/// מכשיר שעבד עם גרסה 0.1.88 ומטה: קוד המנהל מחזיר אותו למוסד.
/// אם נשאר בו הקוד ההתחלתי הישן, הוא משמש רק כדי לקבוע קוד חדש.
class ClaimScreen extends StatefulWidget {
  const ClaimScreen({super.key});
  @override
  State<ClaimScreen> createState() => _ClaimScreenState();
}

class _ClaimScreenState extends State<ClaimScreen> {
  String? _old, _new;

  Future<PinReply?> _onPin(String pin) async {
    if (_old == null) return _handle(await app.cloud.claim(pin), pin);
    if (isRetiredAdminPin(pin)) return const PinReply.error('הקוד הישן בוטל. בחרו קוד אחר');
    if (_new == null) {
      setState(() => _new = pin);
      return const PinReply.info('הקישו שוב לאישור');
    }
    if (_new != pin) {
      setState(() => _new = null);
      return const PinReply.error('הקודים לא זהים. מתחילים מחדש');
    }
    return _handle(await app.cloud.claim(_old!, newPin: pin), pin);
  }

  PinReply? _handle(String state, String pin) {
    if (!mounted) return null;
    switch (state) {
      case 'ok':
        app.isAdmin = true;
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AdminScreen()));
        return null;
      case 'choose_new':
        setState(() => _old = pin);
        return const PinReply.info('הקוד הישן בוטל. בחרו קוד מנהל חדש');
      case 'locked':
        return const PinReply.error('יותר מדי ניסיונות. נסו שוב בעוד חצי שעה');
      case 'unknown_device':
        return const PinReply.error('המכשיר לא מוכר. חזרו אחורה וחברו אותו עם קוד מוסד');
      case 'offline':
        setState(() => _new = null);
        return const PinReply.error('אין חיבור לאינטרנט. נסו שוב');
      default:
        setState(() => _old = _new = null);
        return const PinReply.error('קוד מנהל לא נכון');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: PinPad(
              header: const RobotAvatar(color: RK.orange, size: 76),
              title: _old == null ? 'כניסת מנהל' : 'קוד מנהל חדש',
              subtitle: _old == null ? 'הקישו את קוד המנהל שלכם' : 'בחרו 4 ספרות שרק אתם יודעים',
              onComplete: _onPin,
            ),
          ),
        ),
      );
}
