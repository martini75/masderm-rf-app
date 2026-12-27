import base64, json, os, re, sys, time, urllib.error, urllib.request
import jwt
pem = base64.b64decode(os.environ["ASC_KEY_P8_BASE64"]).decode()
t = int(time.time())
tok = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"}, pem, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
def get(p):
    try:
        return json.load(urllib.request.urlopen(urllib.request.Request("https://api.appstoreconnect.apple.com"+p, headers={"Authorization": "Bearer "+tok})))
    except urllib.error.HTTPError as e:
        print(p.split("?")[0].rsplit("/",1)[-1], e.code); return {"data": []}
app = get("/v1/apps?filter[bundleId]=com.sharifjano.masdermrf")["data"][0]["id"]
subs = get(f"/v1/apps/{app}/betaFeedbackCrashSubmissions?limit=20&sort=-createdDate&fields[betaFeedbackCrashSubmissions]=createdDate,osVersion")["data"]
print("informes:", len(subs))
for s in subs:
    print("==", s["attributes"].get("createdDate"), "iOS", s["attributes"].get("osVersion"))
    log = (get(f"/v1/betaFeedbackCrashSubmissions/{s['id']}/crashLog").get("data") or {})
    log = log.get("attributes", {}).get("logText", "") if log else ""
    # Solo lo técnico: versión, excepción y pilas de la excepción y del hilo que falló.
    keep = False
    for l in log.splitlines():
        if re.match(r"(Version|Exception Type|Exception Codes|Termination Reason|Triggered by Thread):", l): print(l)
        if re.match(r"Last Exception Backtrace|Thread \d+.*Crashed", l): keep = True
        elif not l.strip(): keep = False
        if keep: print("  ", l[:160])
