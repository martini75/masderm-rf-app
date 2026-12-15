"""Estado de TestFlight: grupos internos, builds asignadas y testers.
No imprime correos ni apellidos (el repositorio es público): solo la inicial del nombre."""
import base64, json, os, sys, time, urllib.request, urllib.error
import jwt

BUNDLE_ID = sys.argv[1]
pem = base64.b64decode(os.environ["ASC_KEY_P8_BASE64"]).decode()
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, pem, algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})

def get(path):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path,
                                 headers={"Authorization": f"Bearer {token}"})
    try:
        return json.load(urllib.request.urlopen(req))
    except urllib.error.HTTPError as e:
        print(f"  (Apple responde {e.code} a {path.split('?')[0]})")
        return {"data": []}

def who(a):
    n = (a.get("firstName") or "?").strip()
    return (n[:1] + "***") if n else "?"

app = get(f"/v1/apps?filter[bundleId]={BUNDLE_ID}")["data"][0]
print(f"App: {app['attributes']['name']}")

builds = get(f"/v1/builds?filter[app]={app['id']}&sort=-uploadedDate&limit=5&include=buildBetaDetail,preReleaseVersion")
beta = {i["id"]: i["attributes"] for i in builds.get("included", []) if i["type"] == "buildBetaDetails"}
pre = {i["id"]: i["attributes"] for i in builds.get("included", []) if i["type"] == "preReleaseVersions"}
print("\nÚltimas builds:")
for b in builds["data"]:
    a, r = b["attributes"], b["relationships"]
    v = pre.get((r.get("preReleaseVersion", {}).get("data") or {}).get("id"), {}).get("version", "?")
    d = beta.get((r.get("buildBetaDetail", {}).get("data") or {}).get("id"), {})
    print(f"  {v} ({a['version']}): procesado={a['processingState']} caducada={a.get('expired')} "
          f"interno={d.get('internalBuildState')} cumplimiento_cifrado={a.get('usesNonExemptEncryption')}")

groups = get(f"/v1/apps/{app['id']}/betaGroups?limit=50")["data"]
for g in groups:
    ga = g["attributes"]
    kind = "INTERNO" if ga.get("isInternalGroup") else "externo"
    print(f"\nGrupo {kind} «{ga['name']}»: distribución automática (todas las builds)={ga.get('hasAccessToAllBuilds')}")
    gb = get(f"/v1/betaGroups/{g['id']}/builds?limit=20")["data"]
    print("  builds asignadas: " + (", ".join(x["attributes"]["version"] for x in gb) or "ninguna"))
    testers = get(f"/v1/betaGroups/{g['id']}/betaTesters?limit=50")["data"]
    print(f"  testers: {len(testers)}")
    for t in testers:
        ta = t["attributes"]
        tb = get(f"/v1/betaTesters/{t['id']}/builds?limit=20")["data"]
        print(f"    - {who(ta)} invitación={ta.get('inviteType')} estado={ta.get('state')} "
              f"builds_disponibles={', '.join(x['attributes']['version'] for x in tb) or 'ninguna'}")

print("\nUsuarios del equipo en App Store Connect:")
for u in get("/v1/users?limit=50")["data"]:
    ua = u["attributes"]
    print(f"  - {who(ua)} roles={','.join(ua.get('roles') or [])} todas_las_apps={ua.get('allAppsVisible')}")
inv = get("/v1/userInvitations?limit=50")["data"]
print(f"Invitaciones pendientes: {len(inv)}")
for i in inv:
    ia = i["attributes"]
    print(f"  - {who(ia)} roles={','.join(ia.get('roles') or [])} caduca={ia.get('expirationDate')}")
