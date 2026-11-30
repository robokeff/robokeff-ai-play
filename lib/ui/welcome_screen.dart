import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../main.dart';
import '../share/whatsapp_share.dart';
import '../update/updater.dart';
import '../vision/camera_rules.dart';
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
                  const SizedBox(height: 28),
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
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginScreen())).then((_) => setState(() {})),
                    child: const Text('מתחילים לשחק', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                  ),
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
  if (u == null) {
    if (!silent) messenger.showSnackBar(const SnackBar(content: Text('יש לכם את הגרסה הכי חדשה ✓')));
    return;
  }
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('יש עדכון חדש!'),
      content: SingleChildScrollView(child: Text('${u.name}\n\n${u.notes}'.trim())),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('אחר כך')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('לעדכן עכשיו')),
      ],
    ),
  );
  if (go == true) await Updater.install(u);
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
