"""דוחות קריסה מ-TestFlight (כשהבודק שלח קריסה/משוב)."""
import os, time, json, urllib.request, jwt
kid, iss, key = os.environ['ASC_KEY_ID'], os.environ['ASC_ISSUER_ID'], os.environ['ASC_KEY_P8']
tok = jwt.encode({'iss': iss, 'iat': int(time.time()), 'exp': int(time.time()) + 900, 'aud': 'appstoreconnect-v1'},
                 key, algorithm='ES256', headers={'kid': kid, 'typ': 'JWT'})
def get(path, raw=False):
    req = urllib.request.Request(path if path.startswith('http') else 'https://api.appstoreconnect.apple.com' + path, headers={'Authorization': 'Bearer ' + tok})
    try:
        with urllib.request.urlopen(req) as r:
            d = r.read(); return d.decode(errors='replace') if raw else json.loads(d)
    except urllib.error.HTTPError as e:
        print('HTTP', e.code, path, e.read().decode()[:300]); return '' if raw else {}
app = get('/v1/apps?filter[bundleId]=il.co.robokeff.robokeffAiPlay')['data'][0]['id']
c = get(f'/v1/apps/{app}/betaFeedbackCrashSubmissions?limit=8')
for x in c.get('data', []):
    a = x['attributes']
    print('CRASH', a.get('createdDate'), a.get('deviceModel'), a.get('osVersion'), a.get('comment'))
    log = get(f"/v1/betaFeedbackCrashSubmissions/{x['id']}/crashLog")
    txt = (log.get('data') or {}).get('attributes', {}).get('logText', '')
    i=txt.find('Last Exception Backtrace'); j=txt.find('Thread 0')
    print(txt[:900]); print(txt[i:j][:5000] if i>=0 else '')
    k=txt.find('Crashed:')
    if i<0 and k>=0: print(txt[k-200:k+4000])
s = get(f'/v1/apps/{app}/betaFeedbackScreenshotSubmissions?limit=8')
for x in s.get('data', []):
    print('FEEDBACK', x['attributes'].get('createdDate'), x['attributes'].get('comment'))
print('crashes:', len(c.get('data', [])))
