"""Revoca los certificados de desarrollo que van dejando las compilaciones en la nube.

  python3 ci/asc_limpiar_certificados.py

Cada ejecución en un Mac nuevo de GitHub crea un certificado «Apple Development» para
firmar el archivo. Apple solo deja tener unos pocos, y al llegar al máximo la subida a
TestFlight falla con «Your account has reached the maximum number of certificates».
Estos certificados solo sirven para firmar en ese Mac de usar y tirar: revocarlos no
afecta a las versiones ya subidas a TestFlight (esas van con el certificado de distribución,
que no se toca). No imprime nombres ni correos: el repositorio es público.
"""
import base64, json, os, sys, time, urllib.error, urllib.request
import jwt

TIPOS_DESARROLLO = {"DEVELOPMENT", "IOS_DEVELOPMENT"}
pem = base64.b64decode(os.environ["ASC_KEY_P8_BASE64"]).decode()


def token():
    t = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": t, "exp": t + 900, "aud": "appstoreconnect-v1"},
                      pem, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def peticion(metodo, path):
    req = urllib.request.Request("https://api.appstoreconnect.apple.com" + path, method=metodo,
                                 headers={"Authorization": f"Bearer {token()}"})
    with urllib.request.urlopen(req) as r:
        cuerpo = r.read()
    return json.loads(cuerpo) if cuerpo else None


certificados = peticion("GET", "/v1/certificates?limit=200&fields[certificates]=certificateType")["data"]
desarrollo = [c for c in certificados if c["attributes"]["certificateType"] in TIPOS_DESARROLLO]
print(f"Certificados en la cuenta: {len(certificados)}; de desarrollo: {len(desarrollo)}")

fallos = 0
for c in desarrollo:
    try:
        peticion("DELETE", f"/v1/certificates/{c['id']}")
    except urllib.error.HTTPError as e:
        fallos += 1
        print(f"No se pudo revocar un certificado de desarrollo (Apple responde {e.code})")
print(f"Revocados: {len(desarrollo) - fallos}")
sys.exit(1 if fallos else 0)
