import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../main.dart';
import '../share/whatsapp_share.dart';
import '../update/updater.dart';
import '../vision/camera_rules.dart';
import 'link_screen.dart';
import 'login_screen.dart';
import 'theme.dart';

/// מסך פתיחה בעיצוב דף הנחיתה.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  String _version = '';
  final _led = List<bool>.generate(35, (i) => const {9, 11, 15, 17, 22, 23, 24}.contains(i));

  int _g = 0; // הדגמת מחוות
  static const _gestures = [
    ('✋', 'יד פתוחה', 'קדימה', Alignment(0, -0.75), 0.0),
    ('✊', 'אגרוף', 'עצור', Alignment(0, 0.1), 0.0),
    ('👉', 'יד ימינה', 'ימינה', Alignment(0.75, 0.1), 0.25),
    ('👈', 'יד שמאלה', 'שמאלה', Alignment(-0.75, 0.1), -0.25),
    ('👇', 'יד למטה', 'אחורה', Alignment(0, 0.8), 0.5),
  ];

  void _students() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginScreen())).then((_) {
        if (mounted) setState(() {});
      });

  static const _features = [
    ('✋', 'שליטה ביד', 'מחוות יד מזיזות את הרובוט'),
    ('🧍', 'גוף וקפיצה', 'שלד הגוף מסומן במצלמה'),
    ('🙂', 'פנים והבעות', 'חיוך והטיית ראש = פקודה'),
    ('🃏', 'כרטיסים', '30 כרטיסים להדפסה'),
    ('🕹️', 'ג\'ויסטיק', 'נוהגים עם האגודל'),
    ('🎤', 'פקודות קוליות', '"קדימה", "עצור", "אדום"'),
    ('🧩', 'תכנות בבלוקים', 'לולאות, תנאים וחיישנים'),
    ('📏', 'הכללים שלי', 'אתם קובעים מה קורה'),
    ('🖼', 'ציורי LED', 'מציירים על מסך הבקר'),
    ('🎵', 'מנגינות', 'מלחינים ומשמיעים'),
    ('🔤', 'טקסט על הבקר', 'עברית ואנגלית'),
    ('🤖', 'רובוט וירטואלי', 'משחקים גם בלי רובוט'),
  ];

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => _version = '${i.version} (${i.buildNumber})');
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => checkForUpdate(context, silent: true));
  }

  @override
  Widget build(BuildContext context) {
    final opens = app.pins.appOpens;
    final entries = app.pins.totalEntries;
    return Scaffold(
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: RK.navy, boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12)]),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: RK.orange, foregroundColor: RK.nightFixed, minimumSize: const Size.fromHeight(58)),
                onPressed: _students,
                icon: const Icon(Icons.groups, size: 26),
                label: const Text('כניסת תלמידים', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: RK.text, minimumSize: const Size.fromHeight(58)),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminGate())),
                icon: const Icon(Icons.school),
                label: const Text('מורה / מנהל'),
              ),
            ),
          ]),
        ),
      ),
      body: Stack(children: [
        const Positioned.fill(child: CustomPaint(painter: DotsPainter())),
        SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 40),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    const RobokeffLogo(size: 48),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      RichText(
                        text: TextSpan(style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: RK.text), children: [
                          TextSpan(text: 'Ai', style: TextStyle(color: RK.accentText)),
                          TextSpan(text: 'keff'),
                        ]),
                      ),
                      Text('BY ROBOKEFF', style: TextStyle(fontSize: 12, letterSpacing: 3, color: RK.muted)),
                    ]),
                    const Spacer(),
                    IconButton(
                      tooltip: RK.light ? 'עיצוב כהה' : 'עיצוב בהיר',
                      icon: Icon(RK.light ? Icons.dark_mode : Icons.light_mode, color: RK.accentText),
                      onPressed: () async {
                        await app.setLight(!RK.light);
                        if (!context.mounted) return;
                        rebuildAll(context);
                        setState(() {});
                      },
                    ),
                  ]),
                  const SizedBox(height: 18),
                  // הלוגו של רובוכיף — בגודל בינוני
                  Center(
                    child: Container(
                    constraints: const BoxConstraints(maxWidth: 200, maxHeight: 110),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 16, offset: Offset(0, 6))],
                    ),
                    child: Image.asset('assets/robokeff_logo.jpg', fit: BoxFit.contain, semanticLabel: 'רובוכיף — חדשנות ומצוינות טכנולוגית'),
                  ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: RK.orange.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: RK.orange.withValues(alpha: 0.4)),
                      ),
                      child: Text('מבית רובוכיף · חינוך לרובוטיקה מאז 2007', style: TextStyle(color: RK.accentText, fontSize: 14)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('המצלמה רואה.', style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, height: 1.05)),
                  RichText(
                    text: TextSpan(style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, height: 1.05, color: RK.text), children: [
                      TextSpan(text: 'הרובוט '),
                      TextSpan(text: 'זז.', style: TextStyle(color: RK.accentText)),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  Text('יד, פנים, גוף, קפיצה, צבע, כרטיס או כדור — הרובוט מבין ומגיב. בלי לכתוב קוד.',
                      style: TextStyle(fontSize: 17, color: RK.muted, height: 1.5)),
                  const SizedBox(height: 16),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final m in cameraModes.values)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(12)),
                        child: Text(m.name, style: TextStyle(fontSize: 14, color: RK.muted)),
                      ),
                  ]),
                  const SizedBox(height: 22),
                  // מונה כניסות
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: RK.navy.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: RK.textA(0.10)),
                    ),
                    child: Row(children: [
                      Expanded(child: _Counter(label: 'פתיחות האפליקציה', value: opens)),
                      Container(width: 1, height: 56, color: RK.textA(0.12)),
                      Expanded(child: _Counter(label: 'כניסות שחקנים', value: entries)),
                    ]),
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: RK.orange, foregroundColor: RK.nightFixed, minimumSize: const Size.fromHeight(60)),
                    onPressed: _students,
                    child: const Text('מתחילים — כניסת תלמידים', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 26),
                  // הדגמה: מחווה → הרובוט זז (כמו בדף הנחיתה)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(22)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      const Text('נסו: מראים מחווה — הרובוט זז', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                        for (final (i, g) in _gestures.indexed)
                          ChoiceChip(label: Text('${g.$1} ${g.$2}'), selected: i == _g, onSelected: (_) => setState(() => _g = i)),
                      ]),
                      const SizedBox(height: 12),
                      Container(
                        height: 170,
                        decoration: BoxDecoration(
                          color: RK.night,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: RK.sky.withValues(alpha: 0.25)),
                        ),
                        child: Stack(children: [
                          const Positioned.fill(child: CustomPaint(painter: DotsPainter())),
                          AnimatedAlign(
                            duration: const Duration(milliseconds: 650),
                            curve: Curves.easeInOutCubic,
                            alignment: _gestures[_g].$4,
                            child: AnimatedRotation(
                              duration: const Duration(milliseconds: 650),
                              turns: _gestures[_g].$5,
                              child: const Padding(padding: EdgeInsets.all(8), child: RobokeffLogo(size: 56)),
                            ),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 8),
                      Text('${_gestures[_g].$1} ${_gestures[_g].$2} ← הרובוט: ${_gestures[_g].$3}',
                          textAlign: TextAlign.center, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: RK.accentText)),
                    ]),
                  ),
                  const SizedBox(height: 26),
                  const Text('מה יש באפליקציה', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  GridView.count(
                    crossAxisCount: MediaQuery.sizeOf(context).width > 600 ? 4 : 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.45,
                    children: [
                      for (final f in _features)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(18), border: Border.all(color: RK.textA(0.08))),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(f.$1, style: const TextStyle(fontSize: 24)),
                            const Spacer(),
                            Text(f.$2, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                            Text(f.$3, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: RK.muted)),
                          ]),
                        ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  const Text('איך מתחילים', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  for (final (i, st) in const [
                    ('כניסת תלמידים', 'לוחצים על השם שלכם ומקישים קוד סודי של 4 ספרות. תלמיד חדש? נרשמים והמורה מאשר.'),
                    ('בוחרים משחק', 'רובוט וירטואלי, מצב מצלמה, ג\'ויסטיק, קול, בלוקים או כרטיסים.'),
                    ('מחברים רובוט M5', 'מדליקים את הבקר ו-Bluetooth, לוחצים "חיבור". הכפתור האדום עוצר הכול.'),
                  ].indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        CircleAvatar(radius: 18, backgroundColor: RK.orange, child: Text('${i + 1}', style: TextStyle(color: RK.nightFixed, fontWeight: FontWeight.w900))),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(st.$1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                            Text(st.$2, style: TextStyle(fontSize: 14.5, color: RK.muted, height: 1.4)),
                          ]),
                        ),
                      ]),
                    ),
                  const SizedBox(height: 16),
                  // הדגמה קטנה: מסך הלד של הבקר
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: RK.navy, borderRadius: BorderRadius.circular(22)),
                    child: Column(children: [
                      const Text('נסו: ציור על מסך הבקר', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 4),
                      Text('לוחצים על הנקודות', style: TextStyle(color: RK.muted, fontSize: 13)),
                      const SizedBox(height: 10),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: RK.nightFixed, borderRadius: BorderRadius.circular(16)),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            for (var y = 0; y < 5; y++)
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                for (var x = 0; x < 7; x++)
                                  GestureDetector(
                                    onTap: () => setState(() => _led[y * 7 + x] = !_led[y * 7 + x]),
                                    child: Container(
                                      margin: const EdgeInsets.all(4),
                                      width: 28,
                                      height: 28,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _led[y * 7 + x] ? const Color(0xFFFF5A6E) : const Color(0xFF1F2B4D),
                                        boxShadow: _led[y * 7 + x] ? const [BoxShadow(color: Color(0xFFFF5A6E), blurRadius: 10)] : null,
                                      ),
                                    ),
                                  ),
                              ]),
                          ]),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 22),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: RK.text, minimumSize: const Size.fromHeight(52)),
                    onPressed: () => checkForUpdate(context),
                    icon: const Icon(Icons.system_update),
                    label: const Text('בדיקת עדכון תוכנה'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52)),
                    onPressed: () => shareApp(context),
                    icon: const Icon(Icons.share),
                    label: const Text('שיתוף בוואטסאפ'),
                  ),
                  const SizedBox(height: 18),
                  Text('גרסה $_version', textAlign: TextAlign.center, style: TextStyle(color: RK.muted, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text('פותח ע״י רובוכיף בע״מ', textAlign: TextAlign.center, style: TextStyle(color: RK.muted, fontSize: 13)),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// בדיקת עדכון. [silent]: לא להציג הודעה אם אין עדכון.
Future<void> checkForUpdate(BuildContext context, {bool silent = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!silent) messenger.showSnackBar(const SnackBar(content: Text('בודקים עדכונים…'), duration: Duration(seconds: 1)));
  final u = await Updater.check();
  if (!context.mounted) return;
  // כבר התחלנו להוריד עדכון ב-20 הדקות האחרונות — לא מציעים שוב (שלא יירדו כמה קבצים)
  final prefs = app.pins.prefs;
  final started = prefs.getInt('update_started_ms') ?? 0;
  if (u != null && silent && DateTime.now().millisecondsSinceEpoch - started < 20 * 60 * 1000) return;
  if (u == null) {
    if (!silent) messenger.showSnackBar(const SnackBar(content: Text('יש לכם את הגרסה הכי חדשה ✓')));
    return;
  }
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('יש עדכון חדש!'),
      content: SingleChildScrollView(child: Text('${u.name}\n\n${u.notes}\n\nתמיד יורדת הגרסה האחרונה בלבד — קובץ אחד.'.trim())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('אחר כך')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('לעדכן עכשיו')),
      ],
    ),
  );
  if (go != true) return;
  await prefs.setInt('update_started_ms', DateTime.now().millisecondsSinceEpoch);
  await Updater.install(u);
}

class _Counter extends StatelessWidget {
  final String label;
  final int value;
  const _Counter({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final digits = value.toString().padLeft(5, '0');
    return Column(children: [
      Text(label, style: TextStyle(fontSize: 13, color: RK.muted)),
      const SizedBox(height: 8),
      Directionality(
        textDirection: TextDirection.ltr,
        child: FittedBox(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final d in digits.split(''))
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                width: 26,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: RK.night,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: RK.sky.withValues(alpha: 0.35)),
                ),
                child: Text(d, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              ),
          ]),
        ),
      ),
    ]);
  }
}

class DotsPainter extends CustomPainter {
  const DotsPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = RK.sky.withValues(alpha: 0.12);
    for (var x = 13.0; x < size.width; x += 26) {
      for (var y = 13.0; y < size.height; y += 26) {
        canvas.drawCircle(Offset(x, y), 1.2, p);
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// הלוגו של Robokeff — ראש רובוט עם אנטנה.
class RobokeffLogo extends StatelessWidget {
  final double size;
  const RobokeffLogo({super.key, this.size = 48});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _LogoPainter());
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 48;
    canvas.scale(k);
    final orange = Paint()..color = RK.orange;
    canvas.drawRRect(RRect.fromLTRBR(1, 21, 6, 33, const Radius.circular(2.5)), orange);
    canvas.drawRRect(RRect.fromLTRBR(42, 21, 47, 33, const Radius.circular(2.5)), orange);
    canvas.drawLine(const Offset(24, 11), const Offset(24, 5), orange
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round);
    canvas.drawCircle(const Offset(24, 4.5), 3.5, Paint()..color = RK.orange);
    canvas.drawRRect(RRect.fromLTRBR(5, 11, 43, 43, const Radius.circular(13)), Paint()..color = RK.blue);
    canvas.drawRRect(RRect.fromLTRBR(10, 16, 38, 34, const Radius.circular(9)), Paint()..color = RK.night);
    final eye = Paint()..color = RK.sky;
    // עין שמאל = עדשת מצלמה
    canvas.drawCircle(const Offset(18, 25), 5.2, eye);
    canvas.drawCircle(const Offset(18, 25), 3.9, Paint()..color = const Color(0xFF1C2C55));
    canvas.drawCircle(const Offset(18, 25), 2.6, eye);
    canvas.drawCircle(const Offset(16.8, 23.8), 0.9, Paint()..color = Colors.white);
    canvas.drawCircle(const Offset(30, 25), 3.2, eye);
    canvas.drawCircle(const Offset(37.5, 15.5), 1.6, Paint()..color = RK.green);
    final smile = Path()
      ..moveTo(19, 38.5)
      ..quadraticBezierTo(24, 41.5, 29, 38.5);
    canvas.drawPath(
        smile,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

/// פותח את וואטסאפ עם הודעה וקישור להורדה.
Future<void> shareApp(BuildContext context) async {
  final ok = await WhatsAppShare.share(from: app.current?.name);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('לא הצלחנו לפתוח את וואטסאפ. בדקו שהוא מותקן בטלפון.')),
    );
  }
}
