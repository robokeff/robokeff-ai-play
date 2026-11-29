import 'package:flutter/material.dart';

import 'theme.dart';

/// תשובה ממסך הקוד: הודעה + האם זו שגיאה (רעידה באדום) או הודעת מידע.
class PinReply {
  final String text;
  final bool isError;
  const PinReply.error(this.text) : isError = true;
  const PinReply.info(this.text) : isError = false;
}

/// מקלדת קוד של 4 ספרות. מתאימה את עצמה לכל גובה ורוחב מסך — כל הספרות תמיד גלויות.
class PinPad extends StatefulWidget {
  final String title;
  final String subtitle;
  final Widget? header;
  final Future<PinReply?> Function(String pin) onComplete; // null = הצלחה
  const PinPad({super.key, required this.title, required this.subtitle, required this.onComplete, this.header});

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _code = '';
  PinReply? _msg;
  bool _busy = false;
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
  static const _dotColors = [RK.orange, RK.sky, RK.green, Color(0xFFFF8FB1)];

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  Future<void> _press(String d) async {
    if (_busy || _code.length >= 4) return;
    setState(() {
      _code += d;
      if (_msg?.isError ?? false) _msg = null;
    });
    if (_code.length < 4) return;
    _busy = true;
    final r = await widget.onComplete(_code);
    if (!mounted) return;
    _busy = false;
    if (r != null) {
      if (r.isError) _shake.forward(from: 0);
      setState(() {
        _msg = r;
        _code = '';
      });
    }
  }

  void _back() {
    if (_code.isNotEmpty) setState(() => _code = _code.substring(0, _code.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final h = box.maxHeight;
      final w = box.maxWidth;
      final compact = h < 560;
      final avatarArea = widget.header == null || h < 480 ? 0.0 : (compact ? 0.0 : 1.0);
      final msgColor = _msg == null ? RK.muted : (_msg!.isError ? const Color(0xFFFF8A95) : RK.green);

      return Column(children: [
        if (avatarArea > 0) ...[widget.header!, SizedBox(height: compact ? 4 : 10)],
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(widget.title, style: TextStyle(fontSize: compact ? 22 : 28, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 4),
        Text(_msg?.text ?? widget.subtitle,
            textAlign: TextAlign.center, style: TextStyle(fontSize: compact ? 15 : 17, color: msgColor, fontWeight: FontWeight.w600)),
        SizedBox(height: compact ? 10 : 18),
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) {
            final t = _shake.value;
            final dx = t == 0 ? 0.0 : 12 * (1 - t) * ((t * 10).floor().isEven ? 1 : -1);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < 4; i++)
                Container(
                  margin: EdgeInsets.symmetric(horizontal: w < 340 ? 5 : 8),
                  width: compact ? 44 : 54,
                  height: compact ? 50 : 62,
                  decoration: BoxDecoration(
                    color: i < _code.length ? RK.navy : Colors.transparent,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      width: 3,
                      color: (_msg?.isError ?? false) ? const Color(0xFFFF6B7A) : (i < _code.length ? _dotColors[i] : Colors.white30),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: i < _code.length
                      ? Container(width: 16, height: 16, decoration: BoxDecoration(color: _dotColors[i], shape: BoxShape.circle))
                      : null,
                ),
            ]),
          ),
        ),
        SizedBox(height: compact ? 10 : 18),
        // המקלדת לוקחת את כל המקום שנשאר ומתחלקת שווה — אין חיתוך.
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420, maxHeight: 420),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(children: [
                  for (final row in const [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                    ['⌫', '0', ''],
                  ])
                    Expanded(
                      child: Row(children: [
                        for (final k in row)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: k.isEmpty ? const SizedBox() : _Key(label: k, onTap: k == '⌫' ? _back : () => _press(k)),
                            ),
                          ),
                      ]),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ]);
    });
  }
}

class _Key extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _Key({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final del = label == '⌫';
    return Semantics(
      button: true,
      label: del ? 'מחיקה' : 'ספרה $label',
      child: Material(
        color: del ? RK.navy2 : RK.navy,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text(label,
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: del ? RK.orange : Colors.white)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
