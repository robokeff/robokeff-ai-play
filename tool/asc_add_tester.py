"""מוסיף את בעל החשבון כבודק פנימי של Aikeff ב-TestFlight (שולח הזמנה למייל)."""
import os, time, json, urllib.request, jwt
kid, iss, key = os.environ['ASC_KEY_ID'], os.environ['ASC_ISSUER_ID'], os.environ['ASC_KEY_P8']
tok = jwt.encode({'iss': iss, 'iat': int(time.time()), 'exp': int(time.time()) + 900, 'aud': 'appstoreconnect-v1'},
                 key, algorithm='ES256', headers={'kid': kid, 'typ': 'JWT'})
def call(method, path, body=None):
    req = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, method=method,
        data=json.dumps(body).encode() if body else None,
        headers={'Authorization': 'Bearer ' + tok, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req) as r:
            t = r.read(); return r.status, (json.loads(t) if t else {})
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()[:800]
EMAIL = 'robokeff@gmail.com'
st, users = call('GET', '/v1/users?limit=50')
print('users:', st, [(u['attributes'].get('username'), u['attributes'].get('roles')) for u in users.get('data', [])] if st == 200 else users)
st, apps = call('GET', '/v1/apps?filter[bundleId]=il.co.robokeff.robokeffAiPlay')
app = apps['data'][0]['id']
st, g = call('GET', f'/v1/apps/{app}/betaGroups')
grp = next(x['id'] for x in g['data'] if x['attributes'].get('isInternalGroup'))
# המייל של המשתמש בחשבון (אם robokeff@gmail.com לא ברשימה — לוקחים את בעל החשבון)
names = [u['attributes'].get('username') for u in users.get('data', [])] if st == 200 else []
email = EMAIL if EMAIL in names or not names else names[0]
print('adding', email)
print(call('POST', '/v1/betaTesters', {'data': {'type': 'betaTesters',
    'attributes': {'email': email, 'firstName': 'Baruch', 'lastName': 'RoboKeff'},
    'relationships': {'betaGroups': {'data': [{'type': 'betaGroups', 'id': grp}]}}}}))
st, t = call('GET', f'/v1/betaGroups/{grp}/betaTesters')
print('testers now:', [(x['attributes'].get('email'), x['attributes'].get('state')) for x in t.get('data', [])])
