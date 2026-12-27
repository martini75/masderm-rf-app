"""Comprueba el formato de los secretos de Apple y prueba la clave contra la API de App Store Connect.
No imprime ningún valor secreto, solo si cada comprobación pasa."""
import base64, os, re, sys, time, urllib.request, urllib.error, json
import jwt  # PyJWT

BUNDLE_ID = sys.argv[1]
ok = True
def check(name, cond, hint):
    global ok
    print(("OK    " if cond else "FALLO ") + name + ("" if cond else f": {hint}"))
    ok &= bool(cond)

env = {k: os.environ.get(k, "").strip() for k in ["APPLE_TEAM_ID", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8_BASE64"]}
for k, v in env.items():
    if v == BUNDLE_ID:
        check(k, False, "contiene el bundle ID de la app, no el valor que toca")
check("APPLE_TEAM_ID", re.fullmatch(r"[A-Z0-9]{10}", env["APPLE_TEAM_ID"]), "debe ser 10 letras/números en mayúsculas (Membership en developer.apple.com)")
check("ASC_KEY_ID", re.fullmatch(r"[A-Z0-9]{10}", env["ASC_KEY_ID"]), "debe ser el Key ID de 10 caracteres de la fila de la clave")
check("ASC_ISSUER_ID", re.fullmatch(r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}", env["ASC_ISSUER_ID"].lower()), "debe ser el Issuer ID (UUID) que aparece encima de la tabla de claves de equipo")
try:
    pem = base64.b64decode(env["ASC_KEY_P8_BASE64"], validate=False).decode()
except Exception:
    pem = ""
check("ASC_KEY_P8_BASE64", "BEGIN PRIVATE KEY" in pem, "no es el .p8 en base64 (usa el comando de PowerShell de la guía)")
if not ok:
    sys.exit(1)

token = jwt.encode({"iss": env["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                   pem, algorithm="ES256", headers={"kid": env["ASC_KEY_ID"], "typ": "JWT"})
req = urllib.request.Request(f"https://api.appstoreconnect.apple.com/v1/apps?filter[bundleId]={BUNDLE_ID}",
                             headers={"Authorization": f"Bearer {token}"})
try:
    data = json.load(urllib.request.urlopen(req))
    check("La clave funciona con App Store Connect", True, "")
    check("La app existe en App Store Connect", len(data.get("data", [])) > 0, f"crea la app con el bundle ID {BUNDLE_ID}")
    if data.get("data"):
        app_id = data["data"][0]["id"]
        req = urllib.request.Request(
            f"https://api.appstoreconnect.apple.com/v1/builds?filter[app]={app_id}&sort=-uploadedDate&limit=5&include=buildBetaDetail",
            headers={"Authorization": f"Bearer {token}"})
        builds = json.load(urllib.request.urlopen(req))
        beta = {i["id"]: i["attributes"] for i in builds.get("included", []) if i["type"] == "buildBetaDetails"}
        print("\nÚltimas builds en App Store Connect:")
        for b in builds.get("data", []):
            a = b["attributes"]
            d = beta.get((b.get("relationships", {}).get("buildBetaDetail", {}).get("data") or {}).get("id"), {})
            print(f"  build {a.get('version')}: procesado={a.get('processingState')} subida={a.get('uploadedDate')} "
                  f"caduca={a.get('expirationDate')} pruebas_internas={d.get('internalBuildState')}")
    # Las subidas no deben crear certificados de desarrollo: este número no debería crecer con ellas.
    req = urllib.request.Request("https://api.appstoreconnect.apple.com/v1/certificates?limit=200&fields[certificates]=certificateType",
                                 headers={"Authorization": f"Bearer {token}"})
    tipos = [c["attributes"]["certificateType"] for c in json.load(urllib.request.urlopen(req))["data"]]
    print(f"\nCertificados en la cuenta: {len(tipos)}; de desarrollo: {sum(t in ('DEVELOPMENT', 'IOS_DEVELOPMENT') for t in tipos)}")
except urllib.error.HTTPError as e:
    check("La clave funciona con App Store Connect", False,
          f"Apple responde {e.code}. Key ID e Issuer ID no corresponden a esta clave, la clave está revocada o es individual en vez de equipo")
sys.exit(0 if ok else 1)
