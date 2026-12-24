#!/usr/bin/env python3
"""סימולציה של תוכנית הפנייה (_rk_turn) מול מנועים מדומים — בלי רובוט.

המנועים המדומים: זמן התנעה, כוח מינימלי שמתחתיו הגלגל לא זז, גלגל חלש, ותנופה אחרי עצירה.
זה בודק את ההיגיון של התוכנית. זה לא מוכיח זווית ברובוט אמיתי.
"""
import re, sys, types, pathlib

SRC = (pathlib.Path(__file__).resolve().parent.parent / 'lib/m5_protocol/m5_repl.dart').read_text(encoding='utf8')
HELPER = re.search(r"static const turnHelper = '''(.*?)''';", SRC, re.S).group(1)


class World:
    def __init__(s, enc=(1, 1), has=True, wrap=False, weak=1.0, dead=22, top=6.3, step=0.01, raises=False):
        s.enc, s.has, s.wrap, s.weak, s.dead, s.top, s.step, s.raises = enc, has, wrap, weak, dead, top, step, raises
        s.t = 0.0; s.cmd = [0, 0]; s.w = [0.0, 0.0]; s.pos = [355.0, 10.0]; s.p0 = list(s.pos); s.stop_at = None

    def wait(s, sec):
        end = s.t + max(sec, s.step)
        while s.t < end - 1e-9:
            dt = 0.002
            for i in (0, 1):
                c = s.cmd[i]
                tgt = 0 if abs(c) < s.dead else (abs(c) - 20) * s.top * (1 if c > 0 else -1)
                if i == 1: tgt *= s.weak
                s.w[i] += (tgt - s.w[i]) * dt / 0.08
                s.pos[i] += s.w[i] * dt
            s.t += dt

    def modules(s):
        m = types.ModuleType('motor'); r = types.ModuleType('rcu'); u = types.ModuleType('utime')
        m.SetMotor = lambda p, v: s.cmd.__setitem__(p - 1, v)
        m.SetMotorStop = lambda p: s.cmd.__setitem__(p - 1, 0)
        if s.has:
            def code(p):
                if s.raises: raise OSError('no motor')
                if not s.enc[p - 1]: return 0
                v = int(s.pos[p - 1]); return v % 360 if s.wrap else v
            m.GetMotorCode = code
        r.SetWaitForTime = s.wait
        u.ticks_ms = lambda: int(s.t * 1000)
        return m, r, u


def seconds(v, T): return round(0.2 + T / (3.5 * (max(30, min(100, v)) - 20)), 2)  # כמו M5Motion.turnSeconds


def run(world, a=1, b=1, v=50, T=180, L=6, clock=True):
    m, r, u = world.modules()
    out = []
    env = {'motor': m, 'rcu': r, 'print': lambda *x: out.append(' '.join(map(str, x)))}
    if clock: sys.modules['utime'] = u
    else: sys.modules['utime'] = None
    exec(HELPER, env)
    env['_rk_turn'](a, b, v, float(T), min(L, T * .25), seconds(v, T))
    stopped = list(world.cmd)
    world.wait(0.5)
    got = [(world.pos[i] - world.p0[i]) for i in (0, 1)]
    return got, stopped, out, world.t


CASES = [
    ('שני מקודדים', {}, 8), ('גלגל אחד חלש ב-15%', {'weak': .85}, 12), ('מקודד 1 לא מחזיר תנועה', {'enc': (0, 1)}, 14),
    ('מקודד 2 לא מחזיר תנועה', {'enc': (1, 0)}, 14), ('מקודד שמתאפס כל סיבוב', {'wrap': True}, 8),
]
# בלי מקודד אין מדידה: בודקים שהפנייה נמשכת בדיוק את הזמן שחושב, ושהכיול מתכנס ל-90°
TIMED = [('אין מקודדים (מחזירים 0)', {'enc': (0, 0)}), ('אין פונקציית מקודד', {'has': False}),
         ('קריאת מקודד נכשלת', {'raises': True}), ('לולאה איטית 30ms', {'step': .03, 'enc': (0, 0)})]


def main():
    bad = 0
    for name, kw, tol in CASES:
        for d in (1, -1):
            for v, T in ((50, 180), (100, 315), (30, 180)):
                got, stopped, out, t = run(World(**kw), a=d, b=d, v=v, T=T)
                robot = sum(abs(x) for x in got) / 2 / T * 90
                want_sign = all((x > 0) == (d > 0) for x in got)
                ok = want_sign and stopped == [0, 0] and abs(robot - 90) <= tol
                bad += not ok
                print(f"{'✓' if ok else '✗'} {name:28} {'ימינה' if d > 0 else 'שמאלה'} v={v:3} T={T}: רובוט {robot:5.1f}°  {t:.1f}s  {out}")
    for name, kw in TIMED:
        for clock in (True, False):
            if not clock and 'step' in kw: continue
            for top in (2.0, 3.5, 6.3):  # רצפה איטית / רגילה / מנוע מהיר
                cal, seq = 1.0, []
                for _ in range(4):
                    T = 180 * cal
                    got, stopped, out, _t = run(World(top=top, **kw), T=T, a=-1, b=-1, clock=clock)
                    robot = sum(abs(x) for x in got) / 2 / 180 * 90
                    seq.append(round(robot)); cal = max(.3, min(6, cal * 90 / robot))
                ok = abs(seq[-1] - 90) <= 5 and stopped == [0, 0] and all(x < 0 for x in got) and 'RKM:0:0:%d' % T in out
                bad += not ok
                print(f"{'✓' if ok else '✗'} {name:28} שעון={clock} מנוע={top}: אחרי כל כיול {seq}")
    print('תקין' if not bad else f'{bad} נכשלו')
    return bad


if __name__ == '__main__':
    sys.exit(1 if main() else 0)
