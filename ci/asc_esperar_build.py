"""Espera a que Apple termine de procesar una compilación subida a TestFlight.

  python3 ci/asc_esperar_build.py <bundle_id> <numero_de_build>

Hasta que Apple no la procesa (10-30 minutos), la compilación no se puede instalar. Si se
avisara a la app antes, la banda «hay una versión nueva» llevaría a un TestFlight sin nada
nuevo. Escribe en $GITHUB_OUTPUT el id de la app en App Store Connect (para el enlace).
No imprime correos ni datos personales: el repositorio es público.
"""
import base64, json, os, sys, time, urllib.error, urllib.request
import jwt

BUNDLE_ID, BUILD = sys.argv[1], sys.argv[2]
ESPERA_MAXIMA = 50 * 60
pem = base64.b64decode(os.environ["ASC_KEY_P8_BASE64"]).decode()


def token():
    t = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"},
                      pem, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def get(path):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path,
                                 headers={"Authorization": f"Bearer {token()}"})
    return json.load(urllib.request.urlopen(req))


app_id = get(f"/v1/apps?filter[bundleId]={BUNDLE_ID}")["data"][0]["id"]
with open(os.environ.get("GITHUB_OUTPUT", os.devnull), "a") as out:
    out.write(f"app_id={app_id}\n")

inicio = time.time()
while True:
    try:
        builds = get(f"/v1/builds?filter[app]={app_id}&filter[version]={BUILD}&limit=1")["data"]
    except urllib.error.HTTPError as e:
        print(f"Apple responde {e.code}; se reintenta")
        builds = []
    estado = builds[0]["attributes"]["processingState"] if builds else "AÚN NO APARECE"
    print(f"Compilación {BUILD}: {estado}")
    if estado == "VALID":
        break
    if estado in ("FAILED", "INVALID"):
        sys.exit(f"Apple rechazó la compilación {BUILD} ({estado})")
    if time.time() - inicio > ESPERA_MAXIMA:
        sys.exit(f"La compilación {BUILD} sigue sin procesar tras {ESPERA_MAXIMA // 60} minutos")
    time.sleep(60)
