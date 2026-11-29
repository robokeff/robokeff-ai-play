import 'package:flutter/material.dart';

import 'theme.dart';

/// מקלדת קוד של 4 ספרות, גדולה ונוחה לילדים.
class PinPad extends StatefulWidget {
  final String title;
  final String subtitle;
  final Widget? header;
  final Future<String?> Function(String pin) onComplete; // מחזיר הודעת שגיאה או null
  const PinPad({super.key, required this.title, required this.subtitle, required this.onComplete, this.header});

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _code = '';
  String? _error;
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
      _error = null;
    });
    if (_code.length == 4) {
      _busy = true;
      final err = await widget.onComplete(_code);
      if (!mounted) return;
      _busy = false;
      if (err != null) {
        _shake.forward(from: 0);
        setState(() {
          _error = err;
          _code = '';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '⌫', '0', ''];
    return Column(
      children: [
        if (widget.header != null) widget.header!,
        const SizedBox(height: 10),
        Text(widget.title, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(_error ?? widget.subtitle,
            style: TextStyle(fontSize: 17, color: _error != null ? const Color(0xFFFF8A95) : RK.muted)),
        const SizedBox(height: 20),
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) {
            final t = _shake.value;
            final dx = t == 0 ? 0.0 : 12 * (1 - t) * ((t * 10).floor().isEven ? 1 : -1);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 54,
                    height: 64,
                    decoration: BoxDecoration(
                      color: i < _code.length ? RK.navy : Colors.transparent,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        width: 3,
                        color: _error != null ? const Color(0xFFFF6B7A) : (i < _code.length ? _dotColors[i] : Colors.white30),
                      ),
                    ),
                    alignment: Alignment.center,
                    child: i < _code.length
                        ? Container(width: 18, height: 18, decoration: BoxDecoration(color: _dotColors[i], shape: BoxShape.circle))
                        : null,
                  ),
              ],
            ),
          ),
        ),
        const Spacer(),
        Directionality(
          textDirection: TextDirection.ltr,
          child: GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.5,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final k in keys)
                if (k.isEmpty)
                  const SizedBox()
                else
                  Material(
                    color: k == '⌫' ? RK.navy2 : RK.navy,
                    borderRadius: BorderRadius.circular(22),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: () {
                        if (k == '⌫') {
                          if (_code.isNotEmpty) setState(() => _code = _code.substring(0, _code.length - 1));
                        } else {
                          _press(k);
                        }
                      },
                      child: Center(
                        child: Text(k,
                            semanticsLabel: k == '⌫' ? 'מחיקה' : 'ספרה $k',
                            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: k == '⌫' ? RK.orange : Colors.white)),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
