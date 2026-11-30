import 'package:flutter/material.dart';

import '../m5_protocol/m5_repl.dart';
import '../main.dart';
import 'connect_screen.dart';
import 'theme.dart';

/// "הכירו את הרובוט": בקר M5-RCU, יציאות P1–P3 ו-M1–M2, מסך הלד, לחצנים, בטיחות ופתרון תקלות.
/// התוכן מבוסס על קורס M5 באתר "מתכנתים בכיף" של רובוכיף.
class RobotGuideScreen extends StatefulWidget {
  const RobotGuideScreen({super.key});
  @override
  State<RobotGuideScreen> createState() => _RobotGuideScreenState();
}

class _Port {
  final String id, title, body;
  const _Port(this.id, this.title, this.body);
}

class _RobotGuideScreenState extends State<RobotGuideScreen> {
  String _port = 'P1';

  List<_Port> get _ports => [
        _Port('P1', 'יציאת מודול P1', 'מחברים חיישן או מודול: מרחק, צבע, הטיה, מגע, אור או מנורה. באפליקציה: ${_using(1)}'),
        _Port('P2', 'יציאת מודול P2', 'עוד חיבור לחיישן או למודול פלט. באפליקציה: ${_using(2)}'),
        _Port('P3', 'יציאת מודול P3', 'עוד חיבור לחיישן או למודול. באפליקציה: ${_using(3)}'),
        const _Port('M1', 'מנוע M1', 'המנוע הראשון — בדרך כלל הגלגל השמאלי. בודקים כל צד לבד לפני נסיעה.'),
        const _Port('M2', 'מנוע M2', 'המנוע השני — בדרך כלל הגלגל הימני. ב-M5 המנועים מורכבים במראה, ולכן בנסיעה ישרה הם מסתובבים בכיוונים מנוגדים.'),
      ];

  String _using(int p) {
    final l = <String>[
      if (M5Ports.distance == p) 'חיישן מרחק',
      if (M5Ports.tilt == p) 'חיישן הטיה',
      if (M5Ports.color == p) 'חיישן צבע',
      if (M5Ports.led == p) 'נורת LED',
      if (M5Ports.touch == p) 'חיישן מגע',
    ];
    return l.isEmpty ? 'לא הוגדר רכיב ליציאה הזו.' : '${l.join(', ')}.';
  }

  static const _sections = [
    ('🧠', 'הבקר — המוח של הרובוט',
        'הבקר מקבל מידע מחיישנים, מבצע את ההוראות בתוכנית ומפעיל מנועים, תצוגה וצלילים. יש בו שלושה חיבורי מודולים P1–P3, שני חיבורי מנועים M1–M2, מסך נקודות 7×5 וסוללה פנימית (מעבד ESP32). החיבור הפיזי והיציאה שבוחרים באפליקציה חייבים להתאים.'),
    ('🔁', 'קלט ← עיבוד ← פלט',
        'קלט: לחיצה, צבע, אור או מרחק. עיבוד: בדיקה בתוכנית — האם נלחץ הכפתור? האם זוהה אדום? פלט: אור במנורה, ציור על המסך, צליל או תנועת מנוע. לדוגמה: חיישן צבע מזהה אדום ← התנאי מתקיים ← המנורה נדלקת.'),
    ('🔌', 'יציאות המודולים P1, P2, P3',
        'כאן מחברים חיישנים ומודולים. גם מנורה חיצונית היא מודול, ולכן גם היא ב-P. רכיבים שונים צריכים יציאות שונות — אם לחצן ב-P1 ומנורה ב-P2, אל תבחרו P1 לשניהם. באפליקציה: מסך החיבור ← "לאן מחוברים החיישנים".'),
    ('⚙️', 'מנועים M1 ו-M2',
        'מנוע ראשון ל-M1 ושני ל-M2. כיוון הנסיעה תלוי גם באופן הרכבת הגלגלים. אם "ימינה" מסובב שמאלה — מדליקים "פניות הפוכות". פנייה במעלות וסיבוב מנוע לפי מעלות דורשים מנוע עם מקודד (BE-3581).'),
    ('🟥', 'מסך ה-LED',
        'מסך של 5 שורות ו-7 עמודות: ציור, מספר וטקסט. באפליקציה: גלריית הציורים, טקסט בעברית ובאנגלית, והבעות פנים שמופיעות על המסך.'),
    ('🔘', 'לחצני הבקר והזמזם',
        'לחצני הבקר (שמאל/ימין) לא צריכים מודול חיצוני. חיישן מגע חיצוני מחברים ליציאת P ובודקים במסך החיבור. לצלילים: צפצוף, מנגינות מהסטודיו, ותווים.'),
    ('📶', 'מתחברים ומריצים',
        'מדליקים את הבקר ובודקים שהוא טעון. מדליקים Bluetooth בטלפון ולוחצים "חיפוש בקר" או "התחברות מחדש". אחרי "מחובר ✓" — מתחילים בבדיקה קטנה: נורה, צפצוף, ואז נסיעה קצרה עם הגלגלים באוויר.'),
    ('📏', 'בודקים חיישן לפני תנאי',
        'בודקים רכיב אחד בכל פעם. בחיישן מרחק או אור מסתכלים בקריאה בשני מצבים ובוחרים סף ביניהם. בחיישן צבע בוחרים צבע מזוהה. רק כשהקריאה יציבה — מוסיפים תנאי ופעולה.'),
    ('🛠', 'אם משהו לא עובד',
        'אין חיבור: בודקים שהבקר דולק ו-Bluetooth פועל, ולוחצים "התחברות מחדש". חיישן לא מגיב: בודקים כבל ויציאת P. מנוע לא נע: בודקים M1/M2, מהירות וסוללה. ציור לא נראה: בודקים בהירות וזמן הצגה. תקלה חוזרת? יומן התקלות במסך החיבור שולח אותה לשיפור.'),
    ('🦺', 'בטיחות',
        'בודקים תנועה לזמן קצר ובמרחב פנוי. מרחיקים אצבעות מגלגלים. עוצרים את התוכנית (הכפתור האדום) לפני שמשנים משהו ברובוט. משתמשים בכבלים ובמטענים של הערכה.'),
  ];

  @override
  Widget build(BuildContext context) {
    final sel = _ports.firstWhere((p) => p.id == _port);
    return Scaffold(
      appBar: AppBar(title: const Text('הכירו את רובוט M5')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Text('בקר M5-RCU, החיבורים, החיישנים והמנועים — וכל מה שצריך כדי שהרובוט יעבוד.', style: TextStyle(color: RK.muted, fontSize: 16)),
          const SizedBox(height: 14),
          // מפת חיבורים אינטראקטיבית
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('מפת החיבורים — לוחצים על חיבור', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final p in ['P1', 'P2', 'P3']) _portChip(p, const Color(0xFF2457F5))]),
                    const SizedBox(height: 8),
                    Container(
                      width: 220,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: const Color(0xFF0B1530), borderRadius: BorderRadius.circular(22), border: Border.all(color: RK.orange, width: 3)),
                      child: Column(children: [
                        const Text('M5-RCU', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
                        const SizedBox(height: 8),
                        for (var y = 0; y < 5; y++)
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            for (var x = 0; x < 7; x++)
                              Container(
                                margin: const EdgeInsets.all(2),
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const {9, 11, 15, 17, 22, 23, 24}.contains(y * 7 + x) ? const Color(0xFFFF5A6E) : const Color(0xFF26355E)),
                              ),
                          ]),
                        const SizedBox(height: 6),
                        const Text('קלט ← תוכנית ← פלט', textDirection: TextDirection.rtl, style: TextStyle(color: Color(0xFFB8C3E6), fontSize: 12)),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final p in ['M1', 'M2']) _portChip(p, const Color(0xFFF08A00))]),
                  ]),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: RK.blue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(sel.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(sel.body, style: const TextStyle(height: 1.45)),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          for (final (i, s) in _sections.indexed)
            Card(
              child: ExpansionTile(
                initiallyExpanded: i == 0,
                leading: Text(s.$1, style: const TextStyle(fontSize: 24)),
                title: Text('${i + 1}. ${s.$2}', style: const TextStyle(fontWeight: FontWeight.w700)),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                children: [Text(s.$3, style: const TextStyle(height: 1.5, fontSize: 15))],
              ),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConnectScreen())).then((_) => setState(() {})),
            icon: const Icon(Icons.bluetooth),
            label: Text(app.m5.isConnected ? 'למסך הרובוט (מחובר ✓)' : 'מתחברים לרובוט'),
          ),
          const SizedBox(height: 8),
          Text('מבוסס על קורס M5 באתר "מתכנתים בכיף" של רובוכיף ועל מדריכי היצרן ZMROBO.', style: TextStyle(color: RK.muted, fontSize: 12)),
        ]),
      ),
    );
  }

  Widget _portChip(String p, Color c) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: ChoiceChip(
          label: Text(p, style: TextStyle(fontWeight: FontWeight.w800, color: _port == p ? Colors.white : null)),
          selected: _port == p,
          selectedColor: c,
          onSelected: (_) => setState(() => _port = p),
        ),
      );
}
