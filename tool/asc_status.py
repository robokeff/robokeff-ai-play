"""מצב הגרסאות של Aikeff ב-App Store Connect (עיבוד, TestFlight) — לאבחון."""
import os, time, json, urllib.request, jwt

kid, iss, key = os.environ['ASC_KEY_ID'], os.environ['ASC_ISSUER_ID'], os.environ['ASC_KEY_P8']
tok = jwt.encode({'iss': iss, 'iat': int(time.time()), 'exp': int(time.time()) + 900, 'aud': 'appstoreconnect-v1'},
                 key, algorithm='ES256', headers={'kid': kid, 'typ': 'JWT'})

def post(path, body):
    req = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, data=json.dumps(body).encode(), method='POST',
                                 headers={'Authorization': 'Bearer ' + tok, 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req) as r:
            return r.status
    except urllib.error.HTTPError as e:
        print('HTTP', e.code, path, e.read().decode()[:600]); return e.code

def get(path):
    req = urllib.request.Request('https://api.appstoreconnect.apple.com' + path, headers={'Authorization': 'Bearer ' + tok})
    try:
        with urllib.request.urlopen(req) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        print('HTTP', e.code, path, e.read().decode()[:600]); return {}

apps = get('/v1/apps?filter[bundleId]=il.co.robokeff.robokeffAiPlay')
print('apps:', [(a['id'], a['attributes']['name'], a['attributes']['bundleId']) for a in apps.get('data', [])])
for a in apps.get('data', []):
    b = get(f"/v1/builds?filter[app]={a['id']}&sort=-uploadedDate&limit=5&include=buildBetaDetail")
    inc = {i['id']: i['attributes'] for i in b.get('included', [])}
    for x in b.get('data', []):
        at = x['attributes']
        det = inc.get(x['relationships']['buildBetaDetail']['data']['id'], {}) if x['relationships'].get('buildBetaDetail', {}).get('data') else {}
        print('build', at.get('version'), at.get('processingState'), at.get('uploadedDate'), 'expired' if at.get('expired') else '',
              'internal:', det.get('internalBuildState'), 'external:', det.get('externalBuildState'))
    g = get(f"/v1/apps/{a['id']}/betaGroups?limit=20")
    for x in g.get('data', []):
        at = x['attributes']
        print('group', at.get('name'), 'internal' if at.get('isInternalGroup') else 'external',
              'publicLink:', at.get('publicLinkEnabled'), at.get('publicLink'))
        # הגרסה החדשה ביותר שעברה עיבוד — לכל קבוצה פנימית (כך היא מגיעה לאייפונים של הצוות)
        newest = next((y for y in b.get('data', []) if y['attributes'].get('processingState') == 'VALID'), None)
        if False and newest and at.get('isInternalGroup'):
            print('   add build', newest['attributes']['version'], '->', post(f"/v1/betaGroups/{x['id']}/relationships/builds", {'data': [{'type': 'builds', 'id': newest['id']}]}))
        bb = get(f"/v1/betaGroups/{x['id']}/builds?limit=5")
        tt = get(f"/v1/betaGroups/{x['id']}/betaTesters?limit=50")
        print('   builds:', [y['attributes'].get('version') for y in bb.get('data', [])], 'testers:', len(tt.get('data', [])))
    for y in b.get('data', [])[:3]:
        sub = get(f"/v1/betaAppReviewSubmissions?filter[build]={y['id']}")
        print('review build', y['attributes'].get('version'), [z['attributes'].get('betaReviewState') for z in sub.get('data', [])])
# 2026-12-02T20:32:16
