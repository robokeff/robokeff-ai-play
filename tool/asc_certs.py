"""רשימת התעודות בחשבון (קריאה בלבד)."""
import os, time, json, urllib.request, jwt
kid, iss, key = os.environ['ASC_KEY_ID'], os.environ['ASC_ISSUER_ID'], os.environ['ASC_KEY_P8']
tok = jwt.encode({'iss': iss, 'iat': int(time.time()), 'exp': int(time.time()) + 900, 'aud': 'appstoreconnect-v1'},
                 key, algorithm='ES256', headers={'kid': kid, 'typ': 'JWT'})
req = urllib.request.Request('https://api.appstoreconnect.apple.com/v1/certificates?limit=50',
                             headers={'Authorization': 'Bearer ' + tok})
d = json.load(urllib.request.urlopen(req))
for c in d['data']:
    a = c['attributes']
    print('CERT', c['id'], a.get('certificateType'), '|', a.get('name'), '|', a.get('displayName'), '|', a.get('expirationDate'))
