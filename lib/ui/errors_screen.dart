import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../diagnostics/error_journal.dart';
import '../main.dart';
import 'theme.dart';

/// יומן תקלות מסודר: תקלות מקובצות, כמה פעמים חזרו, ושליחה לשיפור.
class ErrorsScreen extends StatefulWidget {
  const ErrorsScreen({super.key});
  @override
  State<ErrorsScreen> createState() => _ErrorsScreenState();
}

class _ErrorsScreenState extends State<ErrorsScreen> {
  String _filter = 'all';

  Future<void> _send({bool recurringOnly = false}) async {
    final list = ErrorJournal.sorted().where((e) => !recurringOnly || e.recurring).toList();
    if (list.isEmpty) return;
    final text = ErrorJournal.report(
      only: list,
      extra: 'בקר: ${app.m5.identity?.id ?? 'לא מחובר'} · סוללה: ${app.m5.batteryVolts?.toStringAsFixed(2) ?? '?'}V\n'
          'יומן אחרון:\n${app.m5.log.reversed.take(25).toList().reversed.join('\n')}',
    );
    final ok = await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text.length > 3500 ? text.substring(0, 3500) : text)}'),
        mode: LaunchMode.externalApplication);
    if (!ok) await Clipboard.setData(ClipboardData(text: text));
    ErrorJournal.markSent(list);
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ok ? 'הדוח נפתח בוואטסאפ' : 'הדוח הועתק — אפשר להדביק')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ErrorJournal.sorted();
    final list = all.where((e) => _filter == 'all' || (_filter == 'rec' ? e.recurring : e.category == _filter)).toList();
    final recurring = all.where((e) => e.recurring).length;
    return Scaffold(
      appBar: AppBar(title: const Text('יומן תקלות'), actions: [
        IconButton(
          tooltip: 'העתקת הדוח',
          icon: const Icon(Icons.copy),
          onPressed: () {
            Clipboard.setData(ClipboardData(text: ErrorJournal.report()));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('הדוח הועתק')));
          },
        ),
      ]),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          Text('כל תקלה נשמרת כאן עם מספר הפעמים שקרתה. תקלה שחוזרת 3 פעמים מסומנת "חוזרת" — ואז האפליקציה מציעה לשלוח אותה לשיפור.',
              style: TextStyle(color: RK.muted, height: 1.4)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF25D366)),
                onPressed: all.isEmpty ? null : () => _send(),
                icon: const Icon(Icons.send),
                label: const Text('שליחה לשיפור'),
              ),
            ),
            if (recurring > 0) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(onPressed: () => _send(recurringOnly: true), child: Text('רק חוזרות ($recurring)')),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in [('all', 'הכול'), ('rec', 'חוזרות'), ...ErrorJournal.categoryNames.entries.map((e) => (e.key, e.value))])
              ChoiceChip(label: Text(f.$2), selected: _filter == f.$1, onSelected: (_) => setState(() => _filter = f.$1)),
          ]),
          const SizedBox(height: 10),
          if (list.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Text('אין תקלות 🎉', textAlign: TextAlign.center, style: TextStyle(color: RK.muted, fontSize: 18))),
          for (final e in list)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: e.recurring ? const Color(0xFFEF4444) : RK.navy2,
                  child: Text('×${e.count}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: e.recurring ? Colors.white : RK.text)),
                ),
                title: Text(e.message, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
                subtitle: Text(
                    '${ErrorJournal.categoryNames[e.category] ?? e.category}${e.recurring ? ' · חוזרת' : ''}${e.sent ? ' · נשלחה ✓' : ''} · אחרונה ${e.last.toIso8601String().substring(5, 16).replaceFirst('T', ' ')} · גרסה ${e.version}',
                    style: TextStyle(fontSize: 12, color: RK.muted)),
              ),
            ),
          const SizedBox(height: 10),
          if (all.isNotEmpty)
            TextButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('לנקות את יומן התקלות?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('ביטול')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ניקוי')),
                    ],
                  ),
                );
                if (ok == true) {
                  ErrorJournal.clear();
                  setState(() {});
                }
              },
              icon: const Icon(Icons.delete_outline),
              label: const Text('ניקוי היומן'),
            ),
        ]),
      ),
    );
  }
}
