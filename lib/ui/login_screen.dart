import 'package:flutter/material.dart';

import '../auth/pin_store.dart';
import '../main.dart';
import 'admin_screen.dart';
import 'link_screen.dart';
import 'mode_screen.dart';
import 'pin_pad.dart';
import 'theme.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String _q = '';
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    app.cloud.version.addListener(_refresh);
    _sync();
  }

  @override
  void dispose() {
    app.cloud.version.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    await app.cloud.sync();
    if (mounted) setState(() => _syncing = false);
  }

  void _openPin(Player? p) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => p == null ? const AdminGate() : PinScreen(player: p))).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _register() async {
    final name = await askName(context);
    if (name == null) return;
    final color = RK.playerColors[app.pins.players.length % RK.playerColors.length];
    final p = await app.pins.addPlayer(name, color, approved: false);
    await app.pins.addMine(p);
    if (mounted) _openPin(p);
  }

  @override
  Widget build(BuildContext context) {
    // מכשיר לא מחובר למוסד: רק מי שנכנס או נרשם כאן. תלמיד ותיק מוצא את עצמו לפי שם מלא.
    final all = app.pins.visiblePlayers;
    final searchHidden = app.pins.hasHiddenPlayers;
    final found = searchHidden ? app.pins.findHidden(_q) : const <Player>[];
    final players = searchHidden
        ? [...found, ...all]
        : _q.isEmpty
            ? all
            : all.where((p) => p.name.contains(_q)).toList();
    final wide = MediaQuery.sizeOf(context).width > 600;
    return Scaffold(
      appBar: AppBar(title: const Text('כניסת תלמידים'), actions: [
        _syncing
            ? const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
            : IconButton(tooltip: 'רענון מהענן', onPressed: _sync, icon: const Icon(Icons.cloud_sync)),
      ]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(children: [
            const RobotAvatar(color: RK.blue, size: 64),
            const SizedBox(height: 10),
            const FittedBox(child: Text('מי משחק היום?', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800))),
            Text(
                all.isEmpty && searchHidden
                    ? 'כבר נרשמתם? כתבו את השם שלכם בדיוק כמו בהרשמה'
                    : all.isEmpty
                    ? (_syncing ? 'טוענים את התלמידים מהענן…' : 'עוד אין תלמידים. הירשמו, והמורה יאשר אתכם')
                    : 'לוחצים על השם שלכם ומקישים את הקוד הסודי (4 ספרות)',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: RK.muted)),
            if (app.cloud.status.isNotEmpty)
              Text(app.cloud.status, style: TextStyle(fontSize: 12, color: RK.muted)),
            const SizedBox(height: 12),
            if (searchHidden || all.length > 6)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  onChanged: (v) => setState(() => _q = v.trim()),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: searchHidden ? 'השם שלי' : 'חיפוש שם',
                    helperText: searchHidden && _q.isNotEmpty && found.isEmpty ? 'לא מצאנו את השם הזה במכשיר. בדקו את האיות, או הירשמו' : null,
                    filled: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                  ),
                ),
              ),
            Expanded(
              child: GridView.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: wide ? 4 : 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.95,
                ),
                itemCount: players.length,
                itemBuilder: (context, i) {
                  final p = players[i];
                  return Material(
                    color: RK.navy,
                    borderRadius: BorderRadius.circular(24),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => _openPin(p),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Flexible(child: FittedBox(child: RobotAvatar(color: Color(p.color)))),
                          const SizedBox(height: 8),
                          FittedBox(child: Text(p.name, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
                          if (!p.approved)
                            Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Text('ממתין לאישור', style: TextStyle(fontSize: 13, color: RK.accentText)),
                            ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54), foregroundColor: RK.text),
              onPressed: _register,
              child: const Text('+ הרשמה של שחקן חדש', style: TextStyle(fontSize: 17)),
            ),
            Text('שכחתם את הקוד? המורה יכול לאפס אותו בכניסת מורה.', style: TextStyle(color: RK.muted, fontSize: 13)),
            TextButton(onPressed: () => _openPin(null), child: Text('כניסת מורה / מנהל', style: TextStyle(color: RK.muted, fontSize: 16))),
          ]),
        ),
      ),
    );
  }
}

Future<String?> askName(BuildContext context, {String title = 'איך קוראים לך?', String initial = ''}) async {
  final ctl = TextEditingController(text: initial);
  final name = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: TextField(controller: ctl, autofocus: true, maxLength: 16, decoration: const InputDecoration(hintText: 'שם')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('ביטול')),
        FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('שמירה')),
      ],
    ),
  );
  return (name == null || name.isEmpty) ? null : name;
}

/// מסך קוד. [player] = null → כניסת מנהל. [setFor] → המנהל קובע קוד לשחקן.
class PinScreen extends StatefulWidget {
  final Player? player;
  final bool adminSetsPin;
  const PinScreen({super.key, required this.player, this.adminSetsPin = false});
  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String? _firstNewPin; // בחירת קוד חדש: מקלידים פעמיים

  bool get _choosing => widget.player != null && (widget.adminSetsPin || widget.player!.pinHash == null);

  void _goAdmin() {
    app.isAdmin = true;
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const AdminScreen()));
  }

  /// מוסד מחובר שעוד אין לו קוד מנהל: קובעים אותו כאן, פעמיים.
  Future<PinReply?> _newAdminPin(String pin) async {
    if (!app.pins.linked) return const PinReply.error('קודם מחברים את המכשיר למוסד');
    // קודם מוודאים מול הענן שבאמת אין קוד, כדי לא לדרוס קוד קיים
    if (!await app.cloud.sync()) return const PinReply.error('אין חיבור לאינטרנט. נסו שוב');
    if (!mounted) return null;
    if (app.pins.logic.adminHash != null) {
      setState(() => _firstNewPin = null);
      return const PinReply.info('למוסד כבר יש קוד מנהל. הקישו אותו');
    }
    if (isRetiredAdminPin(pin)) return const PinReply.error('הקוד הישן בוטל. בחרו קוד אחר');
    if (_firstNewPin == null) {
      setState(() => _firstNewPin = pin);
      return const PinReply.info('הקישו שוב לאישור');
    }
    if (_firstNewPin != pin) {
      setState(() => _firstNewPin = null);
      return const PinReply.error('הקודים לא זהים. מתחילים מחדש');
    }
    await app.pins.setAdminPin(pin);
    if (mounted) _goAdmin();
    return null;
  }

  Future<PinReply?> _onPin(String pin) async {
    final p = widget.player;
    final logic = app.pins.logic;
    if (p == null) {
      if (logic.adminHash == null) return _newAdminPin(pin);
      if (logic.isAdmin(pin)) {
        _goAdmin();
        return null;
      }
      return const PinReply.error('קוד מנהל לא נכון');
    }
    if (_choosing) {
      if (logic.isAdmin(pin)) return const PinReply.error('את הקוד הזה אי אפשר. בחרו קוד אחר');
      if (_firstNewPin == null) {
        setState(() => _firstNewPin = pin);
        return const PinReply.info('מעולה! הקישו את אותו קוד שוב לאישור');
      }
      if (_firstNewPin != pin) {
        setState(() => _firstNewPin = null);
        return const PinReply.error('הקודים לא זהים. מתחילים מחדש');
      }
      await app.pins.setPin(p, pin);
      if (!widget.adminSetsPin) await app.pins.addMine(p);
      if (!mounted) return null;
      if (widget.adminSetsPin) {
        Navigator.pop(context, true);
        return null;
      }
      if (!p.approved) {
        _waitingForApproval();
        return null;
      }
      await _enter(p);
      return null;
    }
    var result = logic.check(p, pin, DateTime.now());
    // המנהל קבע קוד חדש, והמכשיר הזה לא מחובר למוסד: בודקים מול השרת
    if (result == PinResult.wrong && !app.pins.linked && app.pins.guestFlags[p.id] == 'changed') {
      if (await app.cloud.tryChangedPin(p, pin)) result = p.approved ? PinResult.ok : PinResult.pending;
      if (!mounted) return null;
    }
    if (result == PinResult.ok || result == PinResult.pending) await app.pins.addMine(p);
    if (!mounted) return null;
    switch (result) {
      case PinResult.ok:
        await _enter(p);
        return null;
      case PinResult.admin:
        _goAdmin();
        return null;
      case PinResult.pending:
        _waitingForApproval();
        return null;
      case PinResult.wrong:
        return const PinReply.error('אופס, לא נכון. נסו שוב!');
      case PinResult.locked:
        return const PinReply.error('יותר מדי ניסיונות. חכו דקה או קראו למנהל');
      case PinResult.needsNewPin:
        setState(() {});
        return const PinReply.info('בחרו קוד חדש של 4 ספרות');
    }
  }

  void _waitingForApproval() {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('נרשמת! 🎉'),
        content: const Text('הקוד נשמר. עכשיו המנהל צריך לאשר אותך, ואז אפשר להיכנס עם הקוד.'),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('הבנתי'))],
      ),
    ).then((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _enter(Player p) async {
    app.current = p;
    app.isAdmin = false;
    await app.pins.countEntry(p);
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const ModeScreen()), (r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.player;
    final String title, subtitle;
    if (p == null) {
      title = 'כניסת מנהל';
      subtitle = app.pins.logic.adminHash == null ? 'עוד אין קוד מנהל. בחרו קוד חדש של 4 ספרות' : 'הקישו קוד מנהל';
    } else if (widget.adminSetsPin) {
      title = 'קוד חדש ל${p.name}';
      subtitle = 'הקישו 4 ספרות';
    } else {
      title = 'שלום ${p.name}!';
      subtitle = _choosing ? 'בחרו קוד סודי של 4 ספרות' : 'הקישו את הקוד הסודי שלכם';
    }
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: PinPad(
            header: RobotAvatar(color: p == null ? RK.orange : Color(p.color), size: 76),
            title: title,
            subtitle: subtitle,
            onComplete: _onPin,
          ),
        ),
      ),
    );
  }
}
