"""Añade al grupo interno de TestFlight a un usuario del equipo, buscado por nombre de pila.
El correo se lee de App Store Connect y no se imprime (el repositorio es público)."""
import base64, json, os, sys, time, urllib.request, urllib.error
import jwt

BUNDLE_ID, FIRST_NAME = sys.argv[1], sys.argv[2].lower()
pem = base64.b64decode(os.environ["ASC_KEY_P8_BASE64"]).decode()
token = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900,
                    "aud": "appstoreconnect-v1"}, pem, algorithm="ES256",
                   headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})

def call(path, body=None):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path,
                                 data=json.dumps(body).encode() if body else None,
                                 method="POST" if body else "GET",
                                 headers={"Authorization": f"Bearer {token}", "Content-Type": "application/json"})
    try:
        r = urllib.request.urlopen(req)
        raw = r.read()
        return r.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        err = json.loads(e.read() or b"{}")
        return e.code, err

_, apps = call(f"/v1/apps?filter[bundleId]={BUNDLE_ID}")
app_id = apps["data"][0]["id"]
_, users = call("/v1/users?limit=50")
# Coincidencia por inicial del nombre y rol Marketing (sin escribir el correo en el repositorio).
match = [u for u in users["data"] if (u["attributes"].get("firstName") or "").lower().startswith(FIRST_NAME)
         and "MARKETING" in (u["attributes"].get("roles") or [])]
if len(match) != 1:
    sys.exit(f"Usuarios que coinciden con el nombre: {len(match)} (debe ser 1)")
u = match[0]["attributes"]
_, visible = call(f"/v1/users/{match[0]['id']}/visibleApps?limit=50")
print("Usuario encontrado. Ve la app:", u.get("allAppsVisible") or any(a["id"] == app_id for a in visible.get("data", [])))
_, groups = call(f"/v1/apps/{app_id}/betaGroups?limit=50")
internal = [g for g in groups["data"] if g["attributes"].get("isInternalGroup")][0]
status, res = call("/v1/betaTesters", {"data": {"type": "betaTesters", "attributes": {
    "email": u["username"], "firstName": u.get("firstName"), "lastName": u.get("lastName")},
    "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": internal["id"]}]}}}})
if status in (200, 201):
    print(f"Añadido al grupo interno «{internal['attributes']['name']}». Apple le envía la invitación de TestFlight.")
else:
    for e in res.get("errors", []):
        print(f"Apple responde {status}: {e.get('code')} - {e.get('title')}")
    sys.exit(1)
