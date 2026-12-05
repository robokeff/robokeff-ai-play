"""מבטל תעודות פיתוח זמניות שהבנייה בענן יצרה ("Created via API").
לא נוגע בתעודות אחרות (למשל התעודה האישית) ולא בתעודות הפצה."""
import os, time, json, urllib.request, jwt
kid, iss, key = os.environ['ASC_KEY_ID'], os.environ['ASC_ISSUER_ID'], os.environ['ASC_KEY_P8']
tok = jwt.encode({'iss': iss, 'iat': int(time.time()), 'exp': int(time.time()) + 900, 'aud': 'appstoreconnect-v1'},
                 key, algorithm='ES256', headers={'kid': kid, 'typ': 'JWT'})
H = {'Authorization': 'Bearer ' + tok}
d = json.load(urllib.request.urlopen(urllib.request.Request(
    'https://api.appstoreconnect.apple.com/v1/certificates?limit=200', headers=H)))
DEV = {'DEVELOPMENT', 'IOS_DEVELOPMENT', 'MAC_APP_DEVELOPMENT'}
n = 0
for c in d['data']:
    a = c['attributes']
    names = f"{a.get('name')} {a.get('displayName')}"
    if a.get('certificateType') in DEV and 'Created via API' in names:
        urllib.request.urlopen(urllib.request.Request(
            'https://api.appstoreconnect.apple.com/v1/certificates/' + c['id'], headers=H, method='DELETE'))
        print('REVOKED', c['id'], a.get('certificateType'), names)
        n += 1
    else:
        print('KEEP', c['id'], a.get('certificateType'), names)
print('revoked', n)
