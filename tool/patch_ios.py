"""מכין את תיקיית ios שנוצרה ע"י flutter create: שם, הרשאות (מצלמה, מיקרופון, דיבור, Bluetooth),
לאורך בלבד, iOS 15.5 (ML Kit) ו-Podfile עם ההרשאות של permission_handler."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
ios = root / 'ios'

# ---- Info.plist ----
pl = ios / 'Runner/Info.plist'
s = pl.read_text(encoding='utf-8')
keys = {
    'NSCameraUsageDescription': 'המצלמה מזהה תנועות יד, פנים, גוף, צבעים וכרטיסים כדי להזיז את הרובוט.',
    'NSMicrophoneUsageDescription': 'המיקרופון שומע פקודות קוליות לרובוט.',
    'NSSpeechRecognitionUsageDescription': 'זיהוי דיבור הופך פקודות קוליות לתנועות של הרובוט.',
    'NSBluetoothAlwaysUsageDescription': 'Bluetooth מחבר את האפליקציה לרובוט M5.',
    'NSBluetoothPeripheralUsageDescription': 'Bluetooth מחבר את האפליקציה לרובוט M5.',
}
add = ''
for k, v in keys.items():
    if k not in s:
        add += f'\t<key>{k}</key>\n\t<string>{v}</string>\n'
s = re.sub(r'(<key>CFBundleDisplayName</key>\s*<string>)[^<]*(</string>)', r'\1Aikeff\2', s, count=1)
# לאורך בלבד (כמו באנדרואיד)
s = re.sub(r'<key>UISupportedInterfaceOrientations</key>\s*<array>.*?</array>',
           '<key>UISupportedInterfaceOrientations</key>\n\t<array>\n\t\t<string>UIInterfaceOrientationPortrait</string>\n\t</array>',
           s, count=1, flags=re.S)
if 'ITSAppUsesNonExemptEncryption' not in s:
    add += '\t<key>ITSAppUsesNonExemptEncryption</key>\n\t<false/>\n'
idx = s.rfind('</dict>')
s = s[:idx] + add + s[idx:]
pl.write_text(s, encoding='utf-8')

# ---- גרסת iOS מינימלית ----
pbx = ios / 'Runner.xcodeproj/project.pbxproj'
p = pbx.read_text(encoding='utf-8')
p = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.5;', p)
pbx.write_text(p, encoding='utf-8')

# ---- -ObjC: בלי זה ML Kit קורס (קטגוריות Objective-C נזרקות בקישור → unrecognized selector) ----
p = pbx.read_text(encoding='utf-8')
if '"-ObjC"' not in p:
    p = p.replace('PRODUCT_BUNDLE_IDENTIFIER = il.co.robokeff.robokeffAiPlay;',
                  'PRODUCT_BUNDLE_IDENTIFIER = il.co.robokeff.robokeffAiPlay;\n\t\t\t\tOTHER_LDFLAGS = (\n\t\t\t\t\t"$(inherited)",\n\t\t\t\t\t"-ObjC",\n\t\t\t\t);')
    pbx.write_text(p, encoding='utf-8')
    print('ObjC linker flag set:', p.count('"-ObjC"'))

# ---- חתימה אוטומטית עם צוות אפל (רק כשיש APPLE_TEAM_ID) ----
import os
team = os.environ.get('APPLE_TEAM_ID', '').strip()
if team:
    p = pbx.read_text(encoding='utf-8')
    p = p.replace('PRODUCT_BUNDLE_IDENTIFIER = il.co.robokeff.robokeffAiPlay;',
                  f'PRODUCT_BUNDLE_IDENTIFIER = il.co.robokeff.robokeffAiPlay;\n\t\t\t\tDEVELOPMENT_TEAM = {team};\n\t\t\t\tCODE_SIGN_STYLE = Automatic;')
    pbx.write_text(p, encoding='utf-8')
    print('signing team set')

# ---- אייקון: הרובוט AI (assets/icon/icon_1024.png) בכל הגדלים שה-AppIcon דורש ----
import json, subprocess
iconset = ios / 'Runner/Assets.xcassets/AppIcon.appiconset'
src = root / 'assets/icon/icon_1024.png'
if iconset.exists() and src.exists():
    cj = json.loads((iconset / 'Contents.json').read_text())
    for im in cj.get('images', []):
        fn = im.get('filename')
        if not fn:
            continue
        w, _ = im['size'].split('x')
        px = int(round(float(w) * int(im['scale'].rstrip('x'))))
        out = iconset / fn
        subprocess.run(['sips', '-z', str(px), str(px), str(src), '--out', str(out)], check=True, capture_output=True)
    print('app icon set')

# Podfile: לא צריך — כל התוספים (ML Kit, הרשאות, זיהוי היד) הם Swift Packages.
# permission_handler קורא את ההרשאות מה-Info.plist (המפתחות למעלה).
print('ios patched')
