import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../auth/pin_store.dart';
import '../gesture_rules/gesture.dart';
import '../main.dart';
import 'connect_screen.dart';
import 'login_screen.dart' show askName, PinScreen;
import 'm5_settings.dart';
import 'pin_pad.dart';
import 'blocks_screen.dart';
import 'theme.dart';
import 'welcome_screen.dart' show checkForUpdate, shareApp;

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  String _version = '';
  static const _gestureNames = {
    Gesture.openHand: 'יד פתוחה',
    Gesture.fist: 'אגרוף',
    Gesture.handLeft: 'יד שמאלה',
    Gesture.handRight: 'יד ימינה',
  };
  static const _cmdNames = {
    RobotCommand.forward: 'קדימה',
    RobotCommand.backward: 'אחורה',
    RobotCommand.stop: 'עצור',
    RobotCommand.turnLeft: 'פנייה שמאלה',
    RobotCommand.turnRight: 'פנייה ימינה',
  };

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => _version = '${i.version} (${i.buildNumber})');
    });
  }

  void _snack(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<bool> _confirm(String title, String body, {String ok = 'כן', bool danger = false}) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: RK.red) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(ok),
          ),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _delete(Player p) async {
    // אישור כפול לפני מחיקה
    if (!await _confirm('למחוק את ${p.name}?', 'השחקן והקוד שלו יימחקו.', ok: 'המשך', danger: true)) return;
    if (!mounted) return;
    if (!await _confirm('בטוח?', 'אי אפשר לבטל את המחיקה של ${p.name}.', ok: 'מחיקה סופית', danger: true)) return;
    await app.pins.removePlayer(p);
    setState(() {});
    _snack('${p.name} נמחק');
  }

  Future<void> _setPin(Player p) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => PinScreen(player: p, adminSetsPin: true)));
    if (ok == true) {
      setState(() {});
      _snack('הקוד של ${p.name} עודכן');
    }
  }

  Future<void> _rename(Player p) async {
    final n = await askName(context, title: 'שינוי שם', initial: p.name);
    if (n == null) return;
    await app.pins.rename(p, n);
    setState(() {});
  }

  Future<void> _changeAdminPin() async {
    String? first;
    var done = false;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => Scaffold(
          appBar: AppBar(),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: PinPad(
                title: 'קוד מנהל חדש',
                subtitle: 'הקישו 4 ספרות',
                onComplete: (pin) async {
                  if (isRetiredAdminPin(pin)) return const PinReply.error('הקוד הישן בוטל. בחרו קוד אחר');
                  if (first == null) {
                    first = pin;
                    return const PinReply.info('הקישו שוב לאישור');
                  }
                  if (first != pin) {
                    first = null;
                    return const PinReply.error('לא זהה. מתחילים מחדש');
                  }
                  await app.pins.setAdminPin(pin);
                  done = true;
                  if (c.mounted) Navigator.pop(c);
                  return null;
                },
              ),
            ),
          ),
        ),
      ),
    );
    if (done && mounted) _snack('קוד המנהל עודכן');
  }



  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      );

  @override
  Widget build(BuildContext context) {
    final players = app.pins.players;
    final pending = players.where((p) => !p.approved).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('לוח ניהול')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.cloud_sync, size: 30),
              title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('קוד מוסד', style: TextStyle(fontWeight: FontWeight.w700)),
                FittedBox(child: Text(app.cloud.org, textDirection: TextDirection.ltr, style: TextStyle(fontWeight: FontWeight.w800, color: RK.accentText))),
              ]),
              subtitle: Text('${app.cloud.status.isEmpty ? 'עוד לא סונכרן' : app.cloud.status}\nהקוד סודי: מי שמקיש אותו במכשיר רואה את כל התלמידים. מחברים מכשיר חדש ב"מורה / מנהל" עם הקוד הזה.'),
              isThreeLine: true,
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                IconButton(
                  tooltip: 'העתקת קוד המוסד',
                  icon: const Icon(Icons.copy),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: app.cloud.org));
                    if (mounted) _snack('קוד המוסד הועתק');
                  },
                ),
                IconButton(
                  tooltip: 'סנכרון עכשיו',
                  icon: const Icon(Icons.sync),
                  onPressed: () async {
                    await app.cloud.sync();
                    if (mounted) setState(() {});
                  },
                ),
              ]),
              onTap: () async {
                final ctl = TextEditingController(text: app.cloud.org);
                final v = await showDialog<String>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('מעבר למוסד אחר'),
                    content: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('קוד קיים מחבר למוסד שלו. קוד חדש פותח מוסד חדש, והתלמידים שבמכשיר הזה יועתקו אליו. לפחות 8 תווים באנגלית או מספרים, וכדאי קוד שקשה לנחש.'),
                      TextField(controller: ctl, autofocus: true, maxLength: 30),
                    ]),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c), child: const Text('ביטול')),
                      FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('שמירה')),
                    ],
                  ),
                );
                if (v == null || v.toLowerCase() == app.cloud.org) return;
                if (!RegExp(r'^[a-zA-Z0-9_-]{8,30}$').hasMatch(v) || v.toLowerCase() == PinStore.legacyOrg) {
                  _snack('הקוד לא נשמר: צריך 8 תווים לפחות, באנגלית או מספרים');
                  return;
                }
                await app.cloud.setOrg(v);
                if (mounted) setState(() {});
              },
            ),
          ),
          // מונים
          Row(children: [
            Expanded(child: _Stat('פתיחות', app.pins.appOpens)),
            const SizedBox(width: 10),
            Expanded(child: _Stat('כניסות', app.pins.totalEntries)),
            const SizedBox(width: 10),
            Expanded(child: _Stat('שחקנים', players.length)),
          ]),

          if (pending.isNotEmpty) ...[
            _section('ממתינים לאישור (${pending.length})'),
            for (final p in pending)
              Card(
                color: RK.warnBg,
                child: ListTile(
                  leading: RobotAvatar(color: Color(p.color), size: 44),
                  title: Text(p.name),
                  subtitle: Text(p.pinHash == null ? 'עוד לא בחר קוד' : 'בחר קוד'),
                  trailing: Wrap(spacing: 4, children: [
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(72, 44), backgroundColor: const Color(0xFF1F8A5B)),
                      onPressed: () async {
                        await app.pins.approve(p);
                        setState(() {});
                        _snack('${p.name} אושר ✓');
                      },
                      child: const Text('אישור'),
                    ),
                    IconButton(tooltip: 'דחייה ומחיקה', icon: const Icon(Icons.close), onPressed: () => _delete(p)),
                  ]),
                ),
              ),
          ],

          _section('שחקנים'),
          if (players.isEmpty) Text('עדיין אין שחקנים', style: TextStyle(color: RK.muted)),
          for (final p in players.where((p) => p.approved))
            Card(
              color: RK.navy,
              child: ListTile(
                leading: RobotAvatar(color: Color(p.color), size: 44),
                title: Text(p.name),
                subtitle: Text('${p.pinHash == null ? 'יבחר קוד בכניסה' : 'קוד פעיל'} · ${p.entries} כניסות'),
                trailing: PopupMenuButton<String>(
                  tooltip: 'פעולות',
                  onSelected: (a) async {
                    switch (a) {
                      case 'pin':
                        await _setPin(p);
                      case 'reset':
                        await app.pins.resetPin(p);
                        setState(() {});
                        _snack('${p.name} יבחר קוד חדש בכניסה הבאה');
                      case 'name':
                        await _rename(p);
                      case 'block':
                        await app.pins.approve(p, value: false);
                        setState(() {});
                      case 'delete':
                        await _delete(p);
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'pin', child: Text('קביעת קוד')),
                    PopupMenuItem(value: 'reset', child: Text('איפוס קוד (השחקן יבחר)')),
                    PopupMenuItem(value: 'name', child: Text('שינוי שם')),
                    PopupMenuItem(value: 'block', child: Text('השהיית שחקן')),
                    PopupMenuItem(value: 'delete', child: Text('מחיקה')),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () async {
              final name = await askName(context, title: 'שם השחקן');
              if (name == null) return;
              final p = await app.pins.addPlayer(name, RK.playerColors[players.length % RK.playerColors.length]);
              setState(() {});
              if (mounted) await _setPin(p);
            },
            icon: const Icon(Icons.person_add),
            label: const Text('הוספת שחקן (מאושר מיד)'),
          ),

          _section('הגדרות מחוות יד'),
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

          _section('רובוט M5'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.extension, size: 30, color: Color(0xFF7C3AED)),
              title: const Text('תוכניות הבלוקים של התלמידים', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('צפייה, סימון ומחיקה — של תלמיד אחד או של כולם'),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AllProgramsScreen())),
            ),
          ),
          M5DriveSettings(onChanged: () => setState(() {})),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConnectScreen())),
            icon: const Icon(Icons.bluetooth),
            label: const Text('חיבור ובדיקות רובוט'),
          ),

          _section('מערכת'),
          Card(
            child: SwitchListTile(
              title: const Text('עיצוב בהיר'),
              secondary: Icon(RK.light ? Icons.light_mode : Icons.dark_mode),
              value: RK.light,
              onChanged: (v) async {
                await app.setLight(v);
                if (!mounted) return;
                rebuildAll(context);
                setState(() {});
              },
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _changeAdminPin, icon: const Icon(Icons.key), label: const Text('שינוי קוד מנהל')),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: () => checkForUpdate(context), icon: const Icon(Icons.system_update), label: const Text('בדיקת עדכון תוכנה')),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white),
            onPressed: () => shareApp(context),
            icon: const Icon(Icons.share),
            label: const Text('שיתוף האפליקציה בוואטסאפ'),
          ),
          const SizedBox(height: 16),
          Text('Aikeff · גרסה $_version', textAlign: TextAlign.center, style: TextStyle(color: RK.muted)),
          Text('פותח ע״י רובוכיף בע״מ', textAlign: TextAlign.center, style: TextStyle(color: RK.muted)),
        ]),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  const _Stat(this.label, this.value);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Text('$value', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: RK.accentText)),
          Text(label, style: TextStyle(fontSize: 13, color: RK.muted)),
        ]),
      );
}
