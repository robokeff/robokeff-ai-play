"""מייצר PDF של כרטיסי Aikeff להדפסה: docs/Aikeff-cards.pdf"""
import io, json, math, sys
import qrcode
from reportlab.lib.pagesizes import A4
from reportlab.lib.units import mm
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.pdfgen import canvas

pdfmetrics.registerFont(TTFont('B', '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'))
pdfmetrics.registerFont(TTFont('R', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf'))
cards = json.load(open(sys.argv[1]))
out = sys.argv[2]

CAT = {'basic': ('בסיס', '#2457F5'), 'sign': ('תמרורים', '#D7263D'), 'number': ('מספרים', '#7C3AED'),
       'shape': ('צורות', '#0891B2'), 'animal': ('חיות', '#1F8A5B'), 'character': ('דמויות', '#F08A00')}

def he(t):  # reportlab לא הופך כיוון — הופכים מילים עבריות, משאירים מספרים
    parts = re.split(r'(\d+)', t)
    return ''.join(p if p.isdigit() else p[::-1] for p in reversed(parts))
import re

def hexc(c, h):
    c.setFillColor(h)

def qr_img(text):
    q = qrcode.QRCode(border=1, box_size=8, error_correction=qrcode.constants.ERROR_CORRECT_M)
    q.add_data(text); q.make(fit=True)
    b = io.BytesIO(); q.make_image().save(b, format='PNG'); b.seek(0)
    return ImageReader(b)

def arrow(c, x, y, s, ang, col):
    c.saveState(); c.translate(x, y); c.rotate(ang); hexc(c, col)
    p = c.beginPath(); p.moveTo(-s*.5, -s*.15); p.lineTo(s*.1, -s*.15); p.lineTo(s*.1, -s*.4); p.lineTo(s*.55, 0)
    p.lineTo(s*.1, s*.4); p.lineTo(s*.1, s*.15); p.lineTo(-s*.5, s*.15); p.close(); c.drawPath(p, fill=1, stroke=0); c.restoreState()

def octagon(c, x, y, r, col):
    hexc(c, col); p = c.beginPath()
    for i in range(8):
        a = math.pi/8 + i*math.pi/4; px, py = x+r*math.cos(a), y+r*math.sin(a)
        p.moveTo(px, py) if i == 0 else p.lineTo(px, py)
    p.close(); c.drawPath(p, fill=1, stroke=0)

def poly(c, pts, col, fill=1, stroke=0, w=1):
    hexc(c, col); c.setStrokeColor(col); c.setLineWidth(w); p = c.beginPath(); p.moveTo(*pts[0])
    for q in pts[1:]: p.lineTo(*q)
    p.close(); c.drawPath(p, fill=fill, stroke=stroke)

def robot(c, x, y, s, col):
    hexc(c, col); c.roundRect(x-s*.45, y-s*.35, s*.9, s*.7, s*.2, fill=1, stroke=0)
    hexc(c, '#0B1530'); c.roundRect(x-s*.33, y-s*.12, s*.66, s*.32, s*.14, fill=1, stroke=0)
    hexc(c, '#7DD3FC'); c.circle(x-s*.15, y+s*.04, s*.07, fill=1, stroke=0); c.circle(x+s*.15, y+s*.04, s*.07, fill=1, stroke=0)
    c.setStrokeColor('#FFB347'); c.setLineWidth(s*.05); c.line(x, y+s*.35, x, y+s*.5); hexc(c, '#FFB347'); c.circle(x, y+s*.52, s*.06, fill=1, stroke=0)
    c.setStrokeColor('#FFFFFF'); c.setLineWidth(s*.04); c.arc(x-s*.12, y-s*.3, x+s*.12, y-s*.14, 200, 140)

def picture(c, code, x, y, s):
    k = code
    if k in ('FORWARD', 'SIGN_GREEN'):
        if k == 'SIGN_GREEN':
            hexc(c, '#14213D'); c.roundRect(x-s*.2, y-s*.45, s*.4, s*.9, s*.1, fill=1, stroke=0)
            for i, col in enumerate(['#5A2020', '#5A5020', '#4ADE80']): hexc(c, col); c.circle(x, y+s*.28-i*s*.28, s*.11, fill=1, stroke=0)
        else: arrow(c, x, y, s*.9, 90, '#2457F5')
    elif k in ('STOP', 'SIGN_STOP'):
        octagon(c, x, y, s*.45, '#D7263D'); hexc(c, '#FFFFFF'); c.setFont('B', s*.2); c.drawCentredString(x, y-s*.07, he('עצור'))
    elif k == 'BACKWARD':
        arrow(c, x, y, s*.9, 270, '#2457F5')
    elif k in ('LEFT', 'SIGN_LEFT'):
        if k.startswith('SIGN'): hexc(c, '#2457F5'); c.circle(x, y, s*.45, fill=1, stroke=0); arrow(c, x, y, s*.7, 180, '#FFFFFF')
        else: arrow(c, x, y, s*.9, 180, '#2457F5')
    elif k in ('RIGHT', 'SIGN_RIGHT'):
        if k.startswith('SIGN'): hexc(c, '#2457F5'); c.circle(x, y, s*.45, fill=1, stroke=0); arrow(c, x, y, s*.7, 0, '#FFFFFF')
        else: arrow(c, x, y, s*.9, 0, '#2457F5')
    elif k == 'SIGN_UTURN':
        hexc(c, '#2457F5'); c.circle(x, y, s*.45, fill=1, stroke=0); c.setStrokeColor('#FFFFFF'); c.setLineWidth(s*.09)
        c.arc(x-s*.2, y-s*.1, x+s*.2, y+s*.3, 0, 180); c.line(x+s*.2, y+s*.1, x+s*.2, y-s*.25); c.line(x-s*.2, y+s*.1, x-s*.2, y-s*.1)
        poly(c, [(x+s*.07, y-s*.2), (x+s*.33, y-s*.2), (x+s*.2, y-s*.38)], '#FFFFFF')
    elif k == 'SIGN_SLOW':
        poly(c, [(x, y+s*.45), (x-s*.48, y-s*.38), (x+s*.48, y-s*.38)], '#D7263D'); poly(c, [(x, y+s*.28), (x-s*.32, y-s*.27), (x+s*.32, y-s*.27)], '#FFFFFF')
        hexc(c, '#14213D'); c.setFont('B', s*.24); c.drawCentredString(x, y-s*.2, '!')
    elif k.startswith('NUM_'):
        hexc(c, '#7C3AED'); c.circle(x, y, s*.45, fill=1, stroke=0); hexc(c, '#FFFFFF'); c.setFont('B', s*.6); c.drawCentredString(x, y-s*.21, k[-1])
    elif k == 'SHAPE_CIRCLE': hexc(c, '#0891B2'); c.circle(x, y, s*.42, fill=1, stroke=0)
    elif k == 'SHAPE_SQUARE': hexc(c, '#0891B2'); c.rect(x-s*.38, y-s*.38, s*.76, s*.76, fill=1, stroke=0)
    elif k == 'SHAPE_TRIANGLE': poly(c, [(x, y+s*.42), (x-s*.45, y-s*.36), (x+s*.45, y-s*.36)], '#0891B2')
    elif k == 'SHAPE_STAR':
        pts = [(x+(s*.46 if i % 2 == 0 else s*.19)*math.cos(math.pi/2+i*math.pi/5), y+(s*.46 if i % 2 == 0 else s*.19)*math.sin(math.pi/2+i*math.pi/5)) for i in range(10)]
        poly(c, pts, '#0891B2')
    elif k == 'ANIMAL_RABBIT':
        hexc(c, '#C9D2EE'); c.ellipse(x-s*.22, y, x-s*.06, y+s*.48, fill=1, stroke=0); c.ellipse(x+s*.06, y, x+s*.22, y+s*.48, fill=1, stroke=0)
        c.circle(x, y-s*.1, s*.3, fill=1, stroke=0); hexc(c, '#14213D'); c.circle(x-s*.1, y-s*.05, s*.04, fill=1, stroke=0); c.circle(x+s*.1, y-s*.05, s*.04, fill=1, stroke=0)
        hexc(c, '#FF8FB1'); c.circle(x, y-s*.15, s*.04, fill=1, stroke=0)
    elif k == 'ANIMAL_TURTLE':
        hexc(c, '#86C06C'); c.circle(x+s*.38, y-s*.08, s*.1, fill=1, stroke=0)
        for dx in (-0.25, 0.2): c.ellipse(x+s*dx-s*.06, y-s*.3, x+s*dx+s*.06, y-s*.16, fill=1, stroke=0)
        hexc(c, '#1F8A5B'); c.wedge(x-s*.38, y-s*.25, x+s*.32, y+s*.45, 0, 180, fill=1, stroke=0)
        hexc(c, '#14213D'); c.circle(x+s*.41, y-s*.05, s*.025, fill=1, stroke=0)
    elif k == 'ANIMAL_SNAKE':
        c.setStrokeColor('#1F8A5B'); c.setLineWidth(s*.12); c.setLineCap(1); p = c.beginPath(); p.moveTo(x-s*.45, y-s*.1)
        p.curveTo(x-s*.25, y+s*.35, x-s*.05, y-s*.4, x+s*.12, y); p.curveTo(x+s*.22, y+s*.22, x+s*.32, y+s*.1, x+s*.38, y+s*.05); c.drawPath(p, stroke=1, fill=0)
        hexc(c, '#14213D'); c.circle(x+s*.38, y+s*.08, s*.025, fill=1, stroke=0)
    elif k == 'ANIMAL_CAT':
        hexc(c, '#F08A00'); poly(c, [(x-s*.33, y+s*.05), (x-s*.28, y+s*.42), (x-s*.05, y+s*.2)], '#F08A00'); poly(c, [(x+s*.33, y+s*.05), (x+s*.28, y+s*.42), (x+s*.05, y+s*.2)], '#F08A00')
        hexc(c, '#F08A00'); c.circle(x, y-s*.05, s*.32, fill=1, stroke=0); hexc(c, '#14213D'); c.circle(x-s*.12, y, s*.045, fill=1, stroke=0); c.circle(x+s*.12, y, s*.045, fill=1, stroke=0)
        c.setStrokeColor('#14213D'); c.setLineWidth(1)
        for dy in (-0.1, -0.15): c.line(x-s*.4, y+s*dy, x-s*.15, y-s*.12); c.line(x+s*.4, y+s*dy, x+s*.15, y-s*.12)
    elif k == 'ANIMAL_DOG':
        hexc(c, '#A0522D'); c.ellipse(x-s*.42, y-s*.25, x-s*.2, y+s*.2, fill=1, stroke=0); c.ellipse(x+s*.2, y-s*.25, x+s*.42, y+s*.2, fill=1, stroke=0)
        hexc(c, '#D9A066'); c.circle(x, y-s*.02, s*.3, fill=1, stroke=0); hexc(c, '#14213D'); c.circle(x-s*.11, y+s*.05, s*.04, fill=1, stroke=0); c.circle(x+s*.11, y+s*.05, s*.04, fill=1, stroke=0)
        c.ellipse(x-s*.07, y-s*.16, x+s*.07, y-s*.06, fill=1, stroke=0)
    elif k == 'ANIMAL_BIRD':
        hexc(c, '#0891B2'); c.circle(x-s*.05, y, s*.3, fill=1, stroke=0); poly(c, [(x+s*.22, y+s*.05), (x+s*.45, y-s*.02), (x+s*.22, y-s*.1)], '#FFB347')
        poly(c, [(x-s*.2, y), (x-s*.45, y+s*.35), (x, y+s*.05)], '#2457F5'); hexc(c, '#FFFFFF'); c.circle(x+s*.08, y+s*.08, s*.07, fill=1, stroke=0)
        hexc(c, '#14213D'); c.circle(x+s*.1, y+s*.08, s*.035, fill=1, stroke=0)
    elif k.startswith('CHAR_'):
        robot(c, x, y, s*.95, {'CHAR_ROBI': '#2457F5', 'CHAR_KEFI': '#F08A00', 'CHAR_ZAP': '#7C3AED', 'CHAR_LULU': '#C0306A'}[k])

W, H = A4
cw, ch = 63*mm, 88*mm
cols, rows = 3, 3
mx, my = (W - cols*cw)/2, (H - rows*ch)/2
c = canvas.Canvas(out, pagesize=A4)
c.setTitle('Aikeff cards'); c.setAuthor('Robokeff')
for i, (code, cat, name, action) in enumerate(cards):
    if i and i % (cols*rows) == 0: c.showPage()
    j = i % (cols*rows); col, row = j % cols, j // cols
    x0 = W - mx - (col+1)*cw; y0 = H - my - (row+1)*ch  # מימין לשמאל
    catname, color = CAT[cat]
    c.setStrokeColor('#C9D2EE'); c.setDash(3, 3); c.setLineWidth(0.6); c.rect(x0, y0, cw, ch); c.setDash()
    pad = 3*mm
    hexc(c, '#FFFFFF'); c.roundRect(x0+pad, y0+pad, cw-2*pad, ch-2*pad, 4*mm, fill=1, stroke=0)
    c.setStrokeColor(color); c.setLineWidth(2); c.roundRect(x0+pad, y0+pad, cw-2*pad, ch-2*pad, 4*mm, fill=0, stroke=1)
    hexc(c, color); c.roundRect(x0+pad, y0+ch-pad-9*mm, cw-2*pad, 9*mm, 4*mm, fill=1, stroke=0); c.rect(x0+pad, y0+ch-pad-9*mm, cw-2*pad, 4*mm, fill=1, stroke=0)
    hexc(c, '#FFFFFF'); c.setFont('B', 10); c.drawRightString(x0+cw-pad-3*mm, y0+ch-pad-6*mm, he(catname)); c.setFont('B', 8); c.drawString(x0+pad+3*mm, y0+ch-pad-6*mm, 'Aikeff')
    picture(c, code, x0+cw/2, y0+ch-pad-9*mm-17*mm, 26*mm)
    hexc(c, '#14213D'); c.setFont('B', 15); c.drawCentredString(x0+cw/2, y0+ch-pad-9*mm-37*mm, he(name))
    c.setFont('R', 8.5); hexc(c, '#3F4A6B'); c.drawCentredString(x0+cw/2, y0+ch-pad-9*mm-42*mm, he(action))
    q = 22*mm; c.drawImage(qr_img('ROBOKEFF:' + code), x0+(cw-q)/2, y0+pad+3*mm, q, q)
c.showPage(); c.save()
print('cards:', len(cards))
